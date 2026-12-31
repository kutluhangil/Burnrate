// Package limits reads the tools' subscription limits from this machine alone, without the
// network: Claude Code's rate_limits as Burnrate's status line hook saved them, the last limits
// Claude Code saved for itself in .claude.json, the rate_limits Codex writes into its rollout logs, the per-model QUOTA_EXHAUSTED replies in Antigravity's CLI
// logs and the quota_exceeded errors in Copilot CLI's session events. Only limit readings are
// kept; prompt and reply text is never decoded.
package limits

import (
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
)

// Options says where each tool keeps what this package reads.
type Options struct {
	CodexRoots       []string // rollout folders ($CODEX_HOME/sessions)
	AntigravityGlobs []string // CLI log patterns (~/.gemini/antigravity*/log/cli-*.log)
	CopilotRoot      string   // ~/.copilot/session-state
	StatusLine       string   // the status line hook's state file
	ClaudeConfig     string   // Claude Code's own state file (~/.claude.json)
}

// Default returns the locations on this machine. statusLine is the hook's state file.
func Default(statusLine string) Options {
	home, _ := os.UserHomeDir()
	codex := os.Getenv("CODEX_HOME")
	if codex == "" {
		codex = filepath.Join(home, ".codex")
	}
	copilot := os.Getenv("COPILOT_HOME")
	if copilot == "" {
		copilot = filepath.Join(home, ".copilot")
	}
	return Options{
		CodexRoots:       []string{filepath.Join(codex, "sessions")},
		AntigravityGlobs: []string{filepath.Join(paths.GeminiDir(), "antigravity*", "log", "cli-*.log")},
		CopilotRoot:      filepath.Join(copilot, "session-state"),
		StatusLine:       statusLine,
		ClaudeConfig:     claudeConfig(home),
	}
}

// claudeConfig is where Claude Code keeps its state: inside CLAUDE_CONFIG_DIR when that is set,
// beside ~/.claude otherwise. BURNRATE_CLAUDE_CONFIG names the file itself (the sandboxed macOS
// app, where the user opens it on its own).
func claudeConfig(home string) string {
	if f := os.Getenv("BURNRATE_CLAUDE_CONFIG"); f != "" {
		return f
	}
	dir, _, _ := strings.Cut(os.Getenv("CLAUDE_CONFIG_DIR"), ",") // the first, as Claude Code does
	if dir = strings.TrimSpace(dir); dir == "" {
		dir = home
	}
	if dir == "" {
		return ""
	}
	return filepath.Join(dir, ".claude.json")
}

// Reader reads limits and remembers what each file gave, so a read only opens files that changed.
type Reader struct {
	opt   Options
	mu    sync.Mutex
	cache map[string]entry
}

type entry struct {
	size  int64
	mod   time.Time
	value any
}

func New(opt Options) *Reader { return &Reader{opt: opt, cache: map[string]entry{}} }

// Read returns the limits of every provider not in disabled that has a reading, in display order.
func (r *Reader) Read(now time.Time, disabled ...string) []model.Limit {
	r.mu.Lock()
	defer r.mu.Unlock()
	readers := []struct {
		id   string
		read func(time.Time) (model.Limit, bool)
	}{
		{model.Claude, r.claude},
		{model.Codex, r.codex},
		{model.Antigravity, r.antigravity},
		{model.Copilot, r.copilot},
	}
	out := []model.Limit{}
	for _, p := range readers {
		if slices.Contains(disabled, p.id) {
			continue
		}
		if l, ok := p.read(now); ok && len(l.Windows) > 0 {
			l.ID = p.id
			for i := range l.Windows {
				l.Windows[i].Confidence = confidence(l.Windows[i].ResetsAt, now)
			}
			out = append(out, l)
		}
	}
	return out
}

// cached returns parse(path) and reuses the last result while the file's size and time hold.
func (r *Reader) cached(path string, parse func(string) any) (any, bool) {
	info, err := os.Stat(path)
	if err != nil {
		delete(r.cache, path)
		return nil, false
	}
	if e, ok := r.cache[path]; ok && e.size == info.Size() && e.mod.Equal(info.ModTime()) {
		return e.value, true
	}
	v := parse(path)
	r.cache[path] = entry{size: info.Size(), mod: info.ModTime(), value: v}
	return v, true
}

func confidence(resets *time.Time, now time.Time) string {
	if resets != nil && !resets.After(now) {
		return model.Stale
	}
	return model.Measured
}

// Window builds a window from its length in minutes. The length decides the id, never the name
// the tool gave the slot: Codex puts a weekly or monthly limit in its "primary" slot.
func Window(minutes int, used float64, resets *time.Time) model.LimitWindow {
	w := model.LimitWindow{Minutes: minutes, UsedPercent: min(max(used, 0), 100), ResetsAt: resets}
	switch {
	case minutes > 0 && minutes <= 360:
		w.ID = "session"
	case minutes >= 9000 && minutes <= 11000:
		w.ID = "weekly"
	case minutes >= 40000 && minutes <= 46000:
		w.ID = "monthly"
	default:
		w.ID = fmt.Sprintf("m%d", minutes)
	}
	switch {
	case minutes%1440 == 0 && minutes >= 1440:
		w.Label = fmt.Sprintf("%d days", minutes/1440)
	case minutes >= 60:
		w.Label = fmt.Sprintf("%d hours", (minutes+30)/60)
	default:
		w.Label = fmt.Sprintf("%d minutes", minutes)
	}
	return w
}

// latest is the last second JSON can carry as a date (year 9999); a later reset is a damaged record.
const latest = 253_402_300_799

// longest is the longest window taken for a limit, in minutes: a year and a day.
const longest = 366 * 24 * 60

// unix turns epoch seconds into a time, nil for zero and for what is no date.
func unix(sec int64) *time.Time {
	if sec <= 0 || sec > latest {
		return nil
	}
	t := time.Unix(sec, 0).UTC()
	return &t
}
