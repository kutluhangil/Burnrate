package limits

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// StatusLine is what Burnrate's Claude Code status line hook keeps: the latest reading of each
// rate limit window and when it changed. Nothing else from the payload is stored.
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

// Limit turns the kept state into Claude's limits.
func (s StatusLine) Limit() (model.Limit, bool) {
	l := model.Limit{Source: model.LimitStatusLine, ObservedAt: s.At}
	for k, w := range s.RateLimits {
		def := statusWindows[k]
		if def.id == "" {
			continue
		}
		win := Window(def.minutes, w.UsedPercentage, unix(w.ResetsAt))
		win.ID = def.id
		l.Windows = append(l.Windows, win)
	}
	sort.Slice(l.Windows, func(i, j int) bool {
		return l.Windows[i].Minutes < l.Windows[j].Minutes ||
			l.Windows[i].Minutes == l.Windows[j].Minutes && l.Windows[i].ID < l.Windows[j].ID
	})
	return l, len(l.Windows) > 0
}

// ReadStatusLine loads the hook's state file; a missing or broken file is an empty state.
func ReadStatusLine(path string) StatusLine {
	var s StatusLine
	if data, err := os.ReadFile(path); err == nil {
		_ = json.Unmarshal(data, &s)
	}
	return s
}

func (r *Reader) claude(time.Time) (model.Limit, bool) {
	if r.opt.StatusLine == "" {
		return model.Limit{}, false
	}
	v, ok := r.cached(r.opt.StatusLine, func(p string) any { return ReadStatusLine(p) })
	s, _ := v.(StatusLine)
	if !ok {
		return model.Limit{}, false
	}
	return s.Limit()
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
