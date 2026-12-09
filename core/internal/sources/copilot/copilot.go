// Package copilot reads GitHub Copilot CLI session events (~/.copilot/session-state/<id>/events.jsonl).
//
// Copilot writes token usage once per session, in its session.shutdown record, per model; a
// session still running, or killed before it shut down, has none yet. The session id is the
// folder name: every session's file is called events.jsonl.
package copilot

import (
	"bytes"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Source struct {
	root string
}

// New reads the session-state folder root.
func New(root string) *Source { return &Source{root: root} }

// Default reads ~/.copilot/session-state, or $COPILOT_HOME/session-state.
func Default() *Source {
	home := os.Getenv("COPILOT_HOME")
	if home == "" {
		h, err := os.UserHomeDir()
		if err != nil {
			return New("")
		}
		home = filepath.Join(h, ".copilot")
	}
	return New(filepath.Join(home, "session-state"))
}

func (s *Source) ID() string { return model.Copilot }

func (s *Source) Files() ([]string, error) {
	if s.root == "" {
		return nil, nil
	}
	return filepath.Glob(filepath.Join(s.root, "*", "events.jsonl"))
}

var (
	// Copilot writes the type first, so a record is told apart by its opening bytes alone.
	markStart    = []byte(`{"type":"session.start"`)
	markShutdown = []byte(`{"type":"session.shutdown"`)
	markTurnEnd  = []byte(`{"type":"assistant.turn_end"`)
	markTime     = []byte(`"timestamp":"`)
)

type usage struct {
	Input      int64 `json:"inputTokens"`
	Output     int64 `json:"outputTokens"`
	CacheRead  int64 `json:"cacheReadTokens"`
	CacheWrite int64 `json:"cacheWriteTokens"`
	Reasoning  int64 `json:"reasoningTokens"`
}

type startLine struct {
	Data struct {
		Context struct {
			Cwd string `json:"cwd"`
		} `json:"context"`
	} `json:"data"`
}

type shutdownLine struct {
	ID        string `json:"id"`
	Timestamp string `json:"timestamp"`
	Data      struct {
		ModelMetrics map[string]struct {
			Requests struct {
				Count int64 `json:"count"`
			} `json:"requests"`
			Usage usage `json:"usage"`
		} `json:"modelMetrics"`
	} `json:"data"`
}

func (s *Source) Read(path string, from sources.Cursor) (sources.Result, error) {
	f, err := os.Open(path)
	if err != nil {
		return sources.Result{Cursor: from}, err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return sources.Result{Cursor: from}, err
	}
	start := from.Offset
	if info.Size() < start {
		start = 0
	}
	if _, err := f.Seek(start, io.SeekStart); err != nil {
		return sources.Result{Cursor: from}, err
	}
	session := filepath.Base(filepath.Dir(path))

	var res sources.Result
	last := info.ModTime() // for a record without a timestamp: the time of the line before it
	offset, err := sources.EachLine(f, start, func(raw []byte) {
		if len(bytes.TrimSpace(raw)) == 0 {
			return
		}
		at, timed := lineTime(raw)
		if timed {
			last = at
		} else {
			at = last
		}
		switch {
		case bytes.HasPrefix(raw, markStart):
			var l startLine
			if json.Unmarshal(raw, &l) != nil {
				res.Skipped++
			} else if l.Data.Context.Cwd != "" {
				res.Project = sources.Project(l.Data.Context.Cwd)
			}
			return // opening Copilot is not work
		case bytes.HasPrefix(raw, markShutdown):
			var l shutdownLine
			if json.Unmarshal(raw, &l) != nil {
				res.Skipped++
				return
			}
			res.Records = append(res.Records, records(session, at, &l)...)
			return // closing it is not work either
		case bytes.HasPrefix(raw, markTurnEnd):
			res.TurnEnd = at
		}
		if timed {
			res.Events = append(res.Events, sources.Event{At: at, Session: session})
		}
	})
	size, mod := info.Size(), info.ModTime()
	if err != nil {
		size, mod = -1, time.Time{}
	}
	res.Cursor = sources.Cursor{Size: size, ModTime: mod, Offset: offset, LastEvent: from.LastEvent}
	return res, err
}

// records turns a shutdown's per-model totals into one record per model. Copilot counts cache
// reads and writes inside inputTokens, and reasoning inside outputTokens.
func records(session string, at time.Time, l *shutdownLine) []sources.Record {
	var out []sources.Record
	for name, m := range l.Data.ModelMetrics {
		u := m.Usage
		if u.Input == 0 && u.Output == 0 {
			continue
		}
		in := max(u.Input, 0)
		read := min(max(u.CacheRead, 0), in)
		write := min(max(u.CacheWrite, 0), in-read)
		out = append(out, sources.Record{
			Key:     sources.Key(model.Copilot, session, l.ID, name),
			At:      at,
			Session: session,
			Model:   name,
			Usage: pricing.Usage{
				Input:        in - read - write,
				Output:       max(u.Output, 0),
				CacheRead:    read,
				CacheWrite5m: write,
				Reasoning:    max(u.Reasoning, 0),
			},
			Prompt: in / max(m.Requests.Count, 1), // a session's total; per request decides the price tier
		})
	}
	return out
}

// lineTime reads a record's top-level timestamp, the last key Copilot writes, without decoding
// the record (most hold message text, which is never decoded).
func lineTime(raw []byte) (time.Time, bool) {
	i := bytes.LastIndex(raw, markTime)
	if i < 0 {
		return time.Time{}, false
	}
	rest := raw[i+len(markTime):]
	end := bytes.IndexByte(rest, '"')
	if end < 0 {
		return time.Time{}, false
	}
	t, err := time.Parse(time.RFC3339Nano, string(rest[:end]))
	return t, err == nil
}
