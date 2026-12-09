package limits

import (
	"bytes"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// Antigravity logs no usage percentage. When a model runs out, its CLI log holds the 429 reply:
// reason QUOTA_EXHAUSTED with the model and quotaResetTimeStamp. That is a measured 100 % until
// the reset. Logs older than the longest window cannot hold one still running.
const (
	agyMaxAge = 8 * 24 * time.Hour
	agyMaxLog = 16 << 20
	agyBlock  = 1024 // how far after the reason the reply's metadata may sit
)

var (
	markExhausted = []byte("QUOTA_EXHAUSTED")
	agyModel      = regexp.MustCompile(`"model":\s*"([^"]{1,128})"`)
	agyReset      = regexp.MustCompile(`"quotaResetTimeStamp":\s*"([^"]{1,64})"`)
)

type exhaustion struct {
	model string
	reset time.Time
}

func (r *Reader) antigravity(now time.Time) (model.Limit, bool) {
	var paths []string
	for _, g := range r.opt.AntigravityGlobs {
		m, _ := filepath.Glob(g)
		paths = append(paths, m...)
	}
	latest := map[string]time.Time{}
	var observed time.Time
	for _, p := range paths {
		info, err := os.Stat(p)
		if err != nil || now.Sub(info.ModTime()) > agyMaxAge {
			continue
		}
		v, ok := r.cached(p, func(p string) any { return exhaustions(p) })
		list, _ := v.([]exhaustion)
		if !ok || len(list) == 0 {
			continue
		}
		observed = later(observed, info.ModTime())
		for _, e := range list {
			if e.reset.After(latest[e.model]) {
				latest[e.model] = e.reset
			}
		}
	}
	l := model.Limit{Source: model.LimitLogs, ObservedAt: observed}
	for m, reset := range latest {
		if !reset.After(now) {
			continue // the model is available again
		}
		t := reset
		l.Windows = append(l.Windows, model.LimitWindow{ID: "model:" + m, Label: m, UsedPercent: 100, ResetsAt: &t})
	}
	sort.Slice(l.Windows, func(i, j int) bool { return l.Windows[i].ID < l.Windows[j].ID })
	return l, len(l.Windows) > 0
}

// exhaustions lists every QUOTA_EXHAUSTED reply in a CLI log.
func exhaustions(path string) []exhaustion {
	f, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer f.Close()
	if info, err := f.Stat(); err == nil && info.Size() > agyMaxLog {
		_, _ = f.Seek(info.Size()-agyMaxLog, io.SeekStart)
	}
	data, err := io.ReadAll(f)
	if err != nil {
		return nil
	}
	var out []exhaustion
	for {
		i := bytes.Index(data, markExhausted)
		if i < 0 {
			return out
		}
		data = data[i+len(markExhausted):]
		block := data[:min(len(data), agyBlock)]
		if next := bytes.Index(block, markExhausted); next >= 0 {
			block = block[:next]
		}
		m, reset := agyModel.FindSubmatch(block), agyReset.FindSubmatch(block)
		if m == nil || reset == nil {
			continue
		}
		t, err := time.Parse(time.RFC3339Nano, string(reset[1]))
		if err != nil {
			continue
		}
		out = append(out, exhaustion{model: string(m[1]), reset: t})
	}
}

func later(a, b time.Time) time.Time {
	if b.After(a) {
		return b
	}
	return a
}
