package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os/exec"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/wailsapp/wails/v3/pkg/services/notifications"
)

// once runs burnrate-core with these arguments and returns what it prints.
func (c *core) once(ctx context.Context, args ...string) (json.RawMessage, error) {
	if c.binary == "" {
		return nil, errNoCore
	}
	cmd := exec.CommandContext(ctx, c.binary, args...)
	hideConsole(cmd)
	out, err := cmd.Output()
	if err != nil {
		return nil, err
	}
	out = []byte(strings.TrimSpace(string(out)))
	if !json.Valid(out) {
		return nil, fmt.Errorf("burnrate-core %s: unexpected output", strings.Join(args, " "))
	}
	return out, nil
}

// --- Claude Code's status line --------------------------------------------------------------

// StatusLine reports whether Burnrate's status line hook is installed for Claude Code.
func (a *App) StatusLine() json.RawMessage { return a.statusLine("status") }

// AllowStatusLine installs the hook; called only when the user clicks Allow. settings.json is
// backed up first and only its statusLine key changes.
func (a *App) AllowStatusLine() json.RawMessage { return a.statusLine("install") }

// UndoStatusLine puts settings.json back as it was.
func (a *App) UndoStatusLine() json.RawMessage { return a.statusLine("uninstall") }

func (a *App) statusLine(arg string) json.RawMessage {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	out, err := a.core.once(ctx, "statusline", arg)
	if err != nil {
		a.problem("statusline", err.Error())
		return nil
	}
	a.mu.Lock()
	delete(a.problems, "statusline")
	a.statusRaw = out
	a.mu.Unlock()
	a.push()
	return out
}

// --- Docker ---------------------------------------------------------------------------------

// dockerWatch asks the core for Docker's state every 15 seconds while the panel is open and its
// Docker box is shown; it runs only read-only docker commands.
type dockerWatch struct {
	mu     sync.Mutex
	cancel context.CancelFunc
}

func (a *App) startDocker() {
	a.mu.Lock()
	wanted := !slices.Contains(a.prefs.HiddenTiles, "docker")
	a.mu.Unlock()
	a.docker.mu.Lock()
	defer a.docker.mu.Unlock()
	if !wanted || a.docker.cancel != nil {
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	a.docker.cancel = cancel
	go func() {
		for {
			read, stop := context.WithTimeout(ctx, 20*time.Second)
			out, err := a.core.once(read, "docker")
			stop()
			if ctx.Err() != nil {
				return
			}
			if err == nil {
				a.mu.Lock()
				a.dockerRaw = out
				a.mu.Unlock()
				a.push()
			}
			select {
			case <-ctx.Done():
				return
			case <-time.After(15 * time.Second):
			}
		}
	}()
}

func (a *App) stopDocker() {
	a.docker.mu.Lock()
	defer a.docker.mu.Unlock()
	if a.docker.cancel != nil {
		a.docker.cancel()
		a.docker.cancel = nil
	}
}

// --- Limit alerts ---------------------------------------------------------------------------

type limitReading struct {
	ID      string `json:"id"`
	Source  string `json:"source"`
	Windows []struct {
		ID          string  `json:"id"`
		Label       string  `json:"label"`
		UsedPercent float64 `json:"used_percent"`
		ResetsAt    *string `json:"resets_at"`
		Confidence  string  `json:"confidence"`
	} `json:"windows"`
}

// limitAlerts are the readings at 80 % and 100 % not told yet: one notification per window,
// level and reset. Plan estimates and stale readings never alert.
func limitAlerts(limits []limitReading, told map[string]bool) []string {
	var due []string
	for _, l := range limits {
		if l.Source == "plan" {
			continue
		}
		for _, w := range l.Windows {
			if w.Confidence != "measured" {
				continue
			}
			level := 0
			switch {
			case w.UsedPercent >= 100:
				level = 100
			case w.UsedPercent >= 80:
				level = 80
			}
			if level == 0 {
				continue
			}
			reset := ""
			if w.ResetsAt != nil {
				reset = *w.ResetsAt
			}
			key := fmt.Sprintf("%s/%s/%s/%d", l.ID, w.ID, reset, level)
			if told[key] {
				continue
			}
			told[key] = true
			due = append(due, key)
		}
	}
	return due
}

func (a *App) notifyLimits(limits []limitReading, p Preferences) {
	if !p.LimitAlerts || a.app == nil {
		return
	}
	a.mu.Lock()
	due := limitAlerts(limits, a.toldLimits)
	a.mu.Unlock()
	lang := language(p.Language)
	for _, key := range due {
		parts := strings.Split(key, "/")
		provider, window, level := parts[0], parts[1], parts[len(parts)-1]
		title := tr(lang, "Limit almost used")
		if level == "100" {
			title = tr(lang, "Limit reached")
		}
		body := providerName(provider) + " · " + windowName(window, lang)
		_ = a.notifier.SendNotification(notifications.NotificationOptions{ID: "limit-" + key, Title: title, Body: body})
	}
}

func providerName(id string) string {
	names := map[string]string{"claude": "Claude", "codex": "Codex", "antigravity": "Antigravity", "gemini": "Gemini CLI", "copilot": "Copilot"}
	if n, ok := names[id]; ok {
		return n
	}
	return id
}

func windowName(id, lang string) string {
	switch {
	case id == "session":
		return tr(lang, "5-hour window")
	case id == "weekly":
		return tr(lang, "Week")
	case id == "monthly":
		return tr(lang, "Month")
	case strings.HasPrefix(id, "model:"):
		return strings.TrimPrefix(id, "model:")
	}
	return id
}
