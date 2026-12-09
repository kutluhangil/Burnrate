package limits

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// Copilot CLI's allowance is monthly and starts over on the 1st at 00:00 UTC. The CLI only sees
// its own spending (the editor and the web spend from the same allowance), so the one measured
// limit it gives is a quota_exceeded error: at that moment the month's allowance was gone.

var (
	markQuotaExceeded = []byte(`"quota_exceeded"`)
	markSessionError  = []byte(`"type":"session.error"`)
)

type copilotError struct {
	Type string `json:"type"`
	Data struct {
		ErrorCode string `json:"errorCode"`
	} `json:"data"`
	Timestamp string `json:"timestamp"`
}

func (r *Reader) copilot(now time.Time) (model.Limit, bool) {
	month := monthStart(now)
	paths, _ := filepath.Glob(filepath.Join(r.opt.CopilotRoot, "*", "events.jsonl"))
	var last time.Time
	for _, p := range paths {
		info, err := os.Stat(p)
		if err != nil || info.ModTime().Before(month) {
			continue
		}
		v, _ := r.cached(p, func(p string) any { return lastQuotaExceeded(p) })
		if t, ok := v.(time.Time); ok && t.After(last) {
			last = t
		}
	}
	if last.Before(month) {
		return model.Limit{}, false // last month's exhaustion ended at the reset
	}
	reset := month.AddDate(0, 1, 0)
	return model.Limit{Source: model.LimitLogs, ObservedAt: last, Windows: []model.LimitWindow{{
		ID: "monthly", Label: "Month", Minutes: 43200, UsedPercent: 100, ResetsAt: &reset,
	}}}, true
}

// lastQuotaExceeded returns the time of the last quota_exceeded error in a session's events.
func lastQuotaExceeded(path string) time.Time {
	data, err := os.ReadFile(path)
	if err != nil || !bytes.Contains(data, markQuotaExceeded) {
		return time.Time{}
	}
	var last time.Time
	for _, line := range bytes.Split(data, []byte{'\n'}) {
		if !bytes.Contains(line, markQuotaExceeded) || !bytes.Contains(line, markSessionError) {
			continue // only error records are decoded, never a message that quotes the words
		}
		var e copilotError
		if json.Unmarshal(line, &e) != nil || e.Type != "session.error" || e.Data.ErrorCode != "quota_exceeded" {
			continue
		}
		if t, err := time.Parse(time.RFC3339Nano, e.Timestamp); err == nil && t.After(last) {
			last = t
		}
	}
	return last
}

func monthStart(now time.Time) time.Time {
	u := now.UTC()
	return time.Date(u.Year(), u.Month(), 1, 0, 0, 0, 0, time.UTC)
}
