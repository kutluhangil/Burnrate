package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sync"
)

// budgetLevel is 0, 80 or 100: how far the spend has reached its limit.
func budgetLevel(used, limit float64) int {
	switch {
	case limit <= 0:
		return 0
	case used >= limit:
		return 100
	case used >= 0.8*limit:
		return 80
	}
	return 0
}

// alert is one budget notification due now.
type alert struct {
	Period string
	Level  int
	Used   float64
	Limit  float64
}

// budgetWatcher sends each 80 % and 100 % alert once per day or month. What was sent is kept
// in a small file so a restart does not repeat it.
type budgetWatcher struct {
	mu   sync.Mutex
	path string
	sent map[string]string
}

func newBudgetWatcher(path string) *budgetWatcher {
	w := &budgetWatcher{path: path, sent: map[string]string{}}
	if data, err := os.ReadFile(path); err == nil {
		_ = json.Unmarshal(data, &w.sent)
	}
	return w
}

func (w *budgetWatcher) check(s *snapshot, daily, monthly float64) []alert {
	if s == nil {
		return nil
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	var due []alert
	for _, c := range []struct {
		id    string
		limit float64
	}{{"today", daily}, {"month", monthly}} {
		p, ok := s.Periods[c.id]
		if !ok || p.Start == "" {
			continue
		}
		level := budgetLevel(p.Cost, c.limit)
		stamp := fmt.Sprintf("%s#%03d", p.Start, level) // zero-padded so "100" sorts after "080"
		if level > 0 && w.sent[c.id] < stamp {
			w.sent[c.id] = stamp
			due = append(due, alert{c.id, level, p.Cost, c.limit})
		}
	}
	if len(due) > 0 {
		if data, err := json.Marshal(w.sent); err == nil {
			_ = os.MkdirAll(filepath.Dir(w.path), 0o755)
			_ = os.WriteFile(w.path, data, 0o644)
		}
	}
	return due
}
