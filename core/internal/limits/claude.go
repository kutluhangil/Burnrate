package limits

import (
	"cmp"
	"encoding/json"
	"os"
	"path/filepath"
	"slices"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// StatusLine is what Burnrate's Claude Code status line hook keeps: the latest reading of each
// rate limit window and when it changed. Nothing else from the payload is stored. Claude Code's own
// saved limits are read into the same shape.
type StatusLine struct {
	At         time.Time               `json:"at"`
	Version    string                  `json:"version,omitempty"`
	RateLimits map[string]StatusWindow `json:"rate_limits"`
}

type StatusWindow struct {
	UsedPercentage float64 `json:"used_percentage"`
	ResetsAt       int64   `json:"resets_at"`
}

// statusWindows maps Claude Code's window keys to their length.
var statusWindows = map[string]struct {
	id      string
	minutes int
}{
	"five_hour":        {"session", 300},
	"seven_day":        {"weekly", 10080},
	"seven_day_opus":   {"weekly_opus", 10080},
	"seven_day_sonnet": {"weekly_sonnet", 10080},
}

// Merge folds one status line payload into the kept state. A window the payload leaves out keeps
// its last reading: Claude Code sends none before a session's first reply. changed reports
// whether anything new was learned.
func Merge(prev StatusLine, payload []byte, now time.Time) (next StatusLine, changed bool) {
	var p struct {
		Version    string                  `json:"version"`
		RateLimits map[string]StatusWindow `json:"rate_limits"`
	}
	next = prev
	if json.Unmarshal(payload, &p) != nil {
		return prev, false
	}
	next.RateLimits = make(map[string]StatusWindow, len(prev.RateLimits)+len(p.RateLimits))
	for k, w := range prev.RateLimits {
		next.RateLimits[k] = w
	}
	for k, w := range p.RateLimits {
		if _, known := statusWindows[k]; !known {
			continue
		}
		if old, ok := prev.RateLimits[k]; !ok || old != w {
			changed = true
		}
		next.RateLimits[k] = w
	}
	if changed {
		next.At = now
		if p.Version != "" {
			next.Version = p.Version
		}
	}
	return next, changed
}

// limit turns the kept state into Claude's limits. A window without a reset says nothing once its
// whole length has passed since the reading.
func (s StatusLine) limit(source string, now time.Time) model.Limit {
	l := model.Limit{Source: source, ObservedAt: s.At}
	for k, w := range s.RateLimits {
		def := statusWindows[k]
		if def.id == "" || w.ResetsAt <= 0 && now.Sub(s.At) > time.Duration(def.minutes)*time.Minute {
			continue
		}
		win := Window(def.minutes, w.UsedPercentage, unix(w.ResetsAt))
		win.ID = def.id
		l.Windows = append(l.Windows, win)
	}
	sortWindows(l.Windows)
	return l
}

// sortWindows puts the shortest window first.
func sortWindows(ws []model.LimitWindow) {
	slices.SortFunc(ws, func(a, b model.LimitWindow) int {
		return cmp.Or(cmp.Compare(a.Minutes, b.Minutes), cmp.Compare(a.ID, b.ID))
	})
}

// ReadStatusLine loads the hook's state file; a missing or broken file is an empty state.
func ReadStatusLine(path string) StatusLine {
	var s StatusLine
	if data, err := os.ReadFile(path); err == nil {
		_ = json.Unmarshal(data, &s)
	}
	return s
}

// readClaudeConfig takes the limits Claude Code last fetched for itself out of its state file. The
// file also holds the account and the user's settings: only the fields named here are decoded, and
// nothing else is kept.
func readClaudeConfig(path string) (StatusLine, bool) {
	var file struct {
		Cached struct {
			FetchedAtMs int64                      `json:"fetchedAtMs"`
			Utilization map[string]json.RawMessage `json:"utilization"`
		} `json:"cachedUsageUtilization"`
	}
	data, err := os.ReadFile(path)
	if err != nil || json.Unmarshal(data, &file) != nil {
		return StatusLine{}, false
	}
	s := StatusLine{RateLimits: map[string]StatusWindow{}}
	if file.Cached.FetchedAtMs <= 0 || file.Cached.FetchedAtMs/1000 > latest {
		return s, true
	}
	s.At = time.UnixMilli(file.Cached.FetchedAtMs).UTC()
	for k := range statusWindows {
		var w struct {
			Utilization *float64   `json:"utilization"`
			ResetsAt    *time.Time `json:"resets_at"`
		}
		raw, ok := file.Cached.Utilization[k]
		if !ok || json.Unmarshal(raw, &w) != nil || w.Utilization == nil {
			continue
		}
		kept := StatusWindow{UsedPercentage: *w.Utilization}
		if w.ResetsAt != nil {
			kept.ResetsAt = w.ResetsAt.Unix()
		}
		s.RateLimits[k] = kept
	}
	return s, true
}

// claude reads the hook's state and Claude Code's own: the newer reading counts, and the other
// one only adds the windows it lacks.
func (r *Reader) claude(now time.Time) (model.Limit, bool) {
	var readings []model.Limit
	if v, ok := r.cached(r.opt.StatusLine, func(p string) any { return ReadStatusLine(p) }); ok {
		readings = append(readings, v.(StatusLine).limit(model.LimitStatusLine, now))
	}
	if v, ok := r.cached(r.opt.ClaudeConfig, func(p string) any {
		s, ok := readClaudeConfig(p)
		if last, seen := r.cache[p].value.(StatusLine); !ok && seen {
			return last // caught while Claude Code was writing it
		}
		return s
	}); ok {
		readings = append(readings, v.(StatusLine).limit(model.LimitCache, now))
	}
	readings = slices.DeleteFunc(readings, func(l model.Limit) bool { return len(l.Windows) == 0 })
	if len(readings) == 0 {
		return model.Limit{}, false
	}
	slices.SortStableFunc(readings, func(a, b model.Limit) int { return b.ObservedAt.Compare(a.ObservedAt) })
	l := readings[0]
	for _, older := range readings[1:] {
		for _, w := range older.Windows {
			if !slices.ContainsFunc(l.Windows, func(have model.LimitWindow) bool { return have.ID == w.ID }) {
				l.Windows = append(l.Windows, w)
			}
		}
	}
	sortWindows(l.Windows)
	return l, true
}

// WriteStatusLine saves the state atomically, so a reader never sees half a file.
func WriteStatusLine(path string, s StatusLine) error {
	data, err := json.Marshal(s)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), ".statusline-*")
	if err != nil {
		return err
	}
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		os.Remove(tmp.Name())
		return err
	}
	if err := tmp.Close(); err != nil {
		os.Remove(tmp.Name())
		return err
	}
	return os.Rename(tmp.Name(), path)
}
