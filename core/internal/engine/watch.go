package engine

import (
	"context"
	"encoding/json"
	"io"
	"os"
	"runtime/debug"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/live"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/quota"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

// Watch timings.
const (
	tick          = time.Second
	relistEvery   = 10 * time.Second // look for new log files
	snapshotEvery = 60 * time.Second // even when nothing changed, so "today" rolls over
	snapshotMin   = 5 * time.Second  // at most this often while logs grow
	coldEvery     = 60 * time.Second // files untouched for IdleFor are checked this often
	saveEvery     = 2 * time.Minute
	refreshEvery  = 6 * time.Hour    // prices and rates; a download happens once a day at most
	refreshRetry  = 10 * time.Minute // after a failed one, e.g. launched without a network
	wholeReadMin  = 15 * time.Second // sources read whole (SQLite) are re-read at most this often
)

type fileState struct {
	src       sources.Source
	size      int64
	mod       time.Time
	lastRead  time.Time
	lastCheck time.Time
	pending   bool   // grew since the last read (throttled sources)
	agent     bool   // a sub-agent's log
	live      string // live-session key: the path, or the parent conversation of a sub-agent
}

// liveKey is the tracker key for a file. An Antigravity sub-agent writes a store of its own, so
// its growth is shown as the conversation that started it. Claude Code sub-agents are not merged:
// their own end-of-turn markers would cut the parent's turn short.
func liveKey(fs *fileState, path string, res sources.Result) string {
	if fs.src.ID() == model.Antigravity && len(res.Events) > 0 {
		fs.live = "antigravity/" + res.Events[len(res.Events)-1].Session
	}
	if fs.live == "" {
		return path
	}
	return fs.live
}

type watcher struct {
	e       *Engine
	out     io.Writer
	tracker *live.Tracker
	files   map[string]*fileState
	errors  map[string]string // last error reported per source
}

// Watch streams NDJSON events to out until ctx is done: a snapshot first (scanning), a full
// snapshot when the initial scan ends, then activity, done, snapshot and error events. Prices and
// rates are refreshed beside it, so a slow or missing network holds nothing up.
func (e *Engine) Watch(ctx context.Context, out io.Writer) error {
	w := &watcher{e: e, out: out, tracker: live.New(),
		files: map[string]*fileState{}, errors: map[string]string{}}

	type refreshResult struct{ prices, rates error }
	refreshCh := make(chan refreshResult, 1)
	refreshing := false
	refresh := func() {
		refreshing = true
		go func() {
			prices, rates := e.Refresh(ctx)
			refreshCh <- refreshResult{prices, rates}
		}()
	}
	refresh()

	first := e.Snapshot()
	first.Scan = model.Scan{State: "scanning", Progress: 0}
	if err := w.emit(first); err != nil {
		return err
	}
	e.opt.Progress = func(done, total int) {
		if total > 0 && (done == total || done%max(total/20, 1) == 0) {
			first.Scan.Progress = float64(done) / float64(total)
			_ = w.emit(first)
		}
	}
	if err := e.ScanAll(); err != nil {
		w.report("ledger", err.Error())
	}
	e.opt.Progress = nil
	debug.FreeOSMemory() // the initial scan's buffers are not needed while watching
	w.relist(true)
	w.reportSources()
	if err := w.emit(e.Snapshot()); err != nil {
		return err
	}

	quotas := make(chan quota.Report)
	if len(e.opt.QuotaFetchers) > 0 {
		go e.pollQuotas(ctx, quotas)
	}

	now := e.opt.Now()
	lastRelist, lastSnap, lastSave := now, now, now
	var nextRefresh time.Time
	snapDirty := false
	t := time.NewTicker(tick)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return e.Save()
		case r := <-quotas:
			if err := w.emit(r); err != nil {
				return err
			}
			e.rememberQuota(r)
			snapDirty = true
			continue
		case res := <-refreshCh:
			refreshing = false
			nextRefresh = e.opt.Now().Add(refreshEvery)
			snapDirty = true
			for source, err := range map[string]error{"pricing": res.prices, "fx": res.rates} {
				if err != nil {
					w.report(source, err.Error())
					nextRefresh = e.opt.Now().Add(refreshRetry)
				}
			}
			continue
		case <-t.C:
		}
		now = e.opt.Now()
		if now.Sub(lastRelist) >= relistEvery {
			w.relist(false)
			lastRelist = now
		}
		changed, err := w.poll(now)
		if err != nil {
			return err
		}
		snapDirty = snapDirty || changed
		if activity, ok := w.tracker.Changed(now); ok {
			if err := w.emit(activity); err != nil {
				return err
			}
		}
		if !refreshing && !now.Before(nextRefresh) {
			refresh()
		}
		if (snapDirty && now.Sub(lastSnap) >= snapshotMin) || now.Sub(lastSnap) >= snapshotEvery {
			w.reportSources()
			if err := w.emit(e.Snapshot()); err != nil {
				return err
			}
			lastSnap, snapDirty = now, false
		}
		if now.Sub(lastSave) >= saveEvery {
			if err := e.Save(); err != nil {
				w.report("ledger", err.Error())
			}
			lastSave = now
		}
	}
}

// relist finds log files. On the first call every file is known as it is now, so only later
// growth counts as activity; files that appear afterwards are read from the start.
func (w *watcher) relist(initial bool) {
	for _, src := range w.e.enabled() {
		paths, err := src.Files()
		if err != nil {
			w.report(src.ID(), err.Error())
		}
		for _, p := range paths {
			if _, ok := w.files[p]; ok {
				continue
			}
			size, mod, err := statFile(src, p)
			if err != nil {
				continue
			}
			fs := &fileState{src: src, size: size, mod: mod}
			if !initial {
				fs.size, fs.mod = -1, time.Time{} // new file: its first poll is growth
			}
			w.files[p] = fs
		}
	}
}

// poll stats files touched recently, reads the ones that grew and feeds the tracker.
// It reports whether the ledger changed.
func (w *watcher) poll(now time.Time) (bool, error) {
	changed := false
	for p, fs := range w.files {
		if fs.size >= 0 && !fs.pending && now.Sub(fs.mod) > live.IdleFor && now.Sub(fs.lastCheck) < coldEvery {
			continue // cold file: a resumed old session is noticed within coldEvery
		}
		fs.lastCheck = now
		size, mod, err := statFile(fs.src, p)
		if err != nil {
			delete(w.files, p)
			continue
		}
		grew := size != fs.size || !mod.Equal(fs.mod)
		if grew {
			fs.size, fs.mod, fs.pending = size, mod, true
		}
		if !fs.pending {
			continue
		}
		_, whole := fs.src.(sources.Stater)
		if whole && now.Sub(fs.lastRead) < wholeReadMin {
			if grew {
				w.tracker.Grew(liveKey(fs, p, sources.Result{}), fs.src.ID(), w.e.project(p), now, time.Time{}, time.Time{})
				if fs.agent {
					w.tracker.Agent(p, fs.src.ID(), now, false)
				}
			}
			continue
		}
		fs.lastRead, fs.pending = now, false
		res, ok := w.e.read(fs.src, p)
		if !ok {
			continue
		}
		changed = changed || len(res.Records) > 0 || len(res.Events) > 0
		var lastEvent time.Time
		for _, ev := range res.Events {
			if ev.At.After(lastEvent) {
				lastEvent = ev.At
			}
		}
		if !grew && !whole {
			continue
		}
		if !grew && res.TurnEnd.IsZero() && (lastEvent.IsZero() || now.Sub(lastEvent) > live.WorkingFor) {
			continue
		}
		fs.agent = res.Agent
		key := liveKey(fs, p, res)
		d := w.tracker.Grew(key, fs.src.ID(), w.e.project(p), now, lastEvent, res.TurnEnd)
		w.tracker.Describe(key, res.Branch, res.Client)
		if name := latestModel(res.Records); name != "" {
			w.tracker.Runs(key, name, w.e.outputPrice(name))
		}
		if fs.agent {
			w.tracker.Agent(p, fs.src.ID(), now, !res.TurnEnd.IsZero() && !res.TurnEnd.Before(lastEvent))
		}
		if d != nil {
			if err := w.emit(d); err != nil {
				return changed, err
			}
		}
	}
	return changed, nil
}

// latestModel is the model of the newest request; empty without any.
func latestModel(records []sources.Record) string {
	var last sources.Record
	for _, r := range records {
		if !r.At.Before(last.At) {
			last = r
		}
	}
	return last.Model
}

// read applies new data from one file to the ledger.
func (e *Engine) read(src sources.Source, path string) (sources.Result, bool) {
	e.mu.Lock()
	defer e.mu.Unlock()
	res, err := src.Read(path, e.l.Files[path].Cursor)
	if err != nil && len(res.Records)+len(res.Events) == 0 {
		return res, false
	}
	e.l.Apply(src.ID(), path, res)
	e.dirty = true
	return res, true
}

func (e *Engine) project(path string) string {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.l.Files[path].Project
}

// reportSources sends an error event when a source's error changes.
func (w *watcher) reportSources() {
	w.e.mu.Lock()
	states := make(map[string]string, len(w.e.l.Sources))
	for id, st := range w.e.l.Sources {
		if st.State == model.SourceError {
			states[id] = st.Error
		}
	}
	w.e.mu.Unlock()
	for id, msg := range states {
		w.report(id, msg)
	}
}

func (w *watcher) report(source, msg string) {
	if w.errors[source] == msg {
		return
	}
	w.errors[source] = msg
	_ = w.emit(model.Error{Type: "error", Source: source, Message: msg})
}

// emit writes one event. An event that cannot be written as JSON is reported and left out: ending
// the watch over it would end every later one the same way.
func (w *watcher) emit(v any) error {
	line, err := json.Marshal(v)
	if err != nil {
		w.report("event", err.Error())
		return nil
	}
	_, err = w.out.Write(append(line, '\n'))
	return err
}

func statFile(src sources.Source, path string) (int64, time.Time, error) {
	if s, ok := src.(sources.Stater); ok {
		return s.Stat(path)
	}
	info, err := os.Stat(path)
	if err != nil {
		return 0, time.Time{}, err
	}
	return info.Size(), info.ModTime(), nil
}
