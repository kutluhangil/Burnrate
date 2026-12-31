package limits

import (
	"bytes"
	"encoding/json"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"slices"
	"sort"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// codexMaxAge bounds the rollouts tried for a reading: none older than the longest window can
// hold one still running. Newer rollouts without a reading (Codex opened and never prompted, or
// `codex exec`) are passed over; each file is read once until it changes.
const codexMaxAge = 31 * 24 * time.Hour

// codexTail is how much of a rollout's end is searched before reading the whole file.
const codexTail = 2 << 20

var markRateLimits = []byte(`"rate_limits":{`)

type codexWindow struct {
	UsedPercent   float64 `json:"used_percent"`
	WindowMinutes int     `json:"window_minutes"`
	ResetsAt      int64   `json:"resets_at"`
}

type codexLine struct {
	Timestamp string `json:"timestamp"`
	Payload   struct {
		Type       string `json:"type"`
		RateLimits *struct {
			Primary   *codexWindow `json:"primary"`
			Secondary *codexWindow `json:"secondary"`
			PlanType  string       `json:"plan_type"`
		} `json:"rate_limits"`
	} `json:"payload"`
}

// codex returns the newest rate_limits reading that names a window.
func (r *Reader) codex(now time.Time) (model.Limit, bool) {
	for _, path := range newestRollouts(r.opt.CodexRoots, now.Add(-codexMaxAge)) {
		v, ok := r.cached(path, func(p string) any {
			l, found := codexReading(p)
			if !found {
				return nil
			}
			return l
		})
		if l, isLimit := v.(model.Limit); ok && isLimit {
			l.Windows = slices.Clone(l.Windows) // Read sets confidence on the copy, not the cache
			return l, true
		}
	}
	return model.Limit{}, false
}

// newestRollouts lists the plain rollout files under roots changed since since, newest first.
func newestRollouts(roots []string, since time.Time) []string {
	type file struct {
		path string
		mod  time.Time
	}
	var files []file
	for _, root := range roots {
		_ = filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				if path == root {
					return fs.SkipDir
				}
				return nil
			}
			name := d.Name()
			if d.IsDir() || !strings.HasPrefix(name, "rollout-") || !strings.HasSuffix(name, ".jsonl") {
				return nil
			}
			if info, err := d.Info(); err == nil && info.ModTime().After(since) {
				files = append(files, file{path, info.ModTime()})
			}
			return nil
		})
	}
	sort.Slice(files, func(i, j int) bool { return files[i].mod.After(files[j].mod) })
	out := make([]string, len(files))
	for i, f := range files {
		out[i] = f.path
	}
	return out
}

// codexReading finds the last record of a rollout whose rate_limits name a window. It searches
// the file's end first and reads the whole file only when the end holds none.
func codexReading(path string) (model.Limit, bool) {
	f, err := os.Open(path)
	if err != nil {
		return model.Limit{}, false
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return model.Limit{}, false
	}
	start := max(info.Size()-codexTail, 0)
	for {
		if _, err := f.Seek(start, io.SeekStart); err != nil {
			return model.Limit{}, false
		}
		data, err := io.ReadAll(f)
		if err != nil {
			return model.Limit{}, false
		}
		if start > 0 { // the first line is cut
			if i := bytes.IndexByte(data, '\n'); i >= 0 {
				data = data[i+1:]
			}
		}
		if l, ok := lastCodexReading(data); ok {
			return l, true
		}
		if start == 0 {
			return model.Limit{}, false
		}
		start = 0
	}
}

func lastCodexReading(data []byte) (model.Limit, bool) {
	for len(data) > 0 {
		i := bytes.LastIndexByte(bytes.TrimRight(data, "\n"), '\n')
		line := data[i+1:]
		data = data[:max(i, 0)]
		if !bytes.Contains(line, markRateLimits) {
			continue
		}
		var l codexLine
		if json.Unmarshal(line, &l) != nil || l.Payload.Type != "token_count" || l.Payload.RateLimits == nil {
			continue
		}
		rl := l.Payload.RateLimits
		var windows []model.LimitWindow
		for _, w := range []*codexWindow{rl.Primary, rl.Secondary} {
			if w != nil && w.WindowMinutes > 0 && w.WindowMinutes <= longest {
				windows = append(windows, Window(w.WindowMinutes, w.UsedPercent, unix(w.ResetsAt)))
			}
		}
		if len(windows) == 0 {
			continue // a "premium" limit without a window, or rate_limits with both slots empty
		}
		at, _ := time.Parse(time.RFC3339Nano, l.Timestamp)
		return model.Limit{Source: model.LimitLogs, Plan: rl.PlanType, ObservedAt: at, Windows: windows}, true
	}
	return model.Limit{}, false
}
