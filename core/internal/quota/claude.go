package quota

import (
	"context"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

// Claude reads Claude Code's subscription windows from api.anthropic.com/api/oauth/usage, the
// endpoint behind Claude Code's /usage, with the sign-in Claude Code stored: the macOS Keychain
// item "Claude Code-credentials", or .credentials.json in the Claude config folder elsewhere.
type Claude struct {
	URL        string
	Dirs       []string                              // config folders searched for .credentials.json
	FromSystem func(context.Context) ([]byte, error) // the Keychain on macOS; nil elsewhere
	Now        func() time.Time
}

func NewClaude() *Claude {
	c := &Claude{URL: "https://api.anthropic.com/api/oauth/usage", Now: time.Now}
	if env := os.Getenv("CLAUDE_CONFIG_DIR"); env != "" {
		for _, d := range strings.Split(env, ",") {
			if d = strings.TrimSpace(d); d != "" {
				c.Dirs = append(c.Dirs, d)
			}
		}
	} else if home, err := os.UserHomeDir(); err == nil {
		c.Dirs = []string{filepath.Join(home, ".claude"), filepath.Join(home, ".config", "claude")}
	}
	if runtime.GOOS == "darwin" {
		c.FromSystem = func(ctx context.Context) ([]byte, error) {
			tctx, cancel := context.WithTimeout(ctx, 5*time.Second)
			defer cancel()
			// Reads the item only; macOS asks the user once whether to allow it.
			return exec.CommandContext(tctx, "/usr/bin/security", "find-generic-password", "-s", "Claude Code-credentials", "-w").Output()
		}
	}
	return c
}

func (*Claude) ID() string { return "claude" }

type claudeCredentials struct {
	OAuth struct {
		AccessToken      string `json:"accessToken"`
		ExpiresAt        int64  `json:"expiresAt"` // Unix milliseconds
		SubscriptionType string `json:"subscriptionType"`
	} `json:"claudeAiOauth"`
}

type claudeWindow struct {
	Utilization *float64 `json:"utilization"`
	Precise     *float64 `json:"utilization_precise"`
	ResetsAt    string   `json:"resets_at"`
}

func (c *Claude) Fetch(ctx context.Context) Provider {
	creds, ok := c.credentials(ctx)
	if !ok {
		return Provider{State: StateMissing}
	}
	if creds.OAuth.ExpiresAt > 0 && c.Now().UnixMilli() >= creds.OAuth.ExpiresAt {
		return failed(errExpired)
	}
	// The response has many more keys, some of other shapes; only these windows are read.
	var body map[string]json.RawMessage
	err := getJSON(ctx, c.URL, map[string]string{
		"Authorization":  "Bearer " + creds.OAuth.AccessToken,
		"anthropic-beta": "oauth-2025-04-20",
	}, &body)
	if err != nil {
		return failed(err)
	}
	p := Provider{State: StateOK, Plan: creds.OAuth.SubscriptionType}
	for _, w := range []struct{ key, id, label string }{
		{"five_hour", "session", "5-hour session"},
		{"seven_day", "weekly", "Week, all models"},
		{"seven_day_opus", "weekly_opus", "Week, Opus"},
		{"seven_day_sonnet", "weekly_sonnet", "Week, Sonnet"},
	} {
		var cw claudeWindow
		if json.Unmarshal(body[w.key], &cw) != nil || cw.Utilization == nil {
			continue
		}
		used := *cw.Utilization
		if cw.Precise != nil {
			used = *cw.Precise
		}
		win := Window{ID: w.id, Label: w.label, UsedPercent: percent(used)}
		if t, err := time.Parse(time.RFC3339, cw.ResetsAt); err == nil {
			win.ResetsAt = &t
		}
		p.Windows = append(p.Windows, win)
	}
	return p
}

func (c *Claude) credentials(ctx context.Context) (claudeCredentials, bool) {
	var raw [][]byte
	if c.FromSystem != nil {
		if b, err := c.FromSystem(ctx); err == nil {
			raw = append(raw, b)
		}
	}
	for _, d := range c.Dirs {
		if b, err := os.ReadFile(filepath.Join(d, ".credentials.json")); err == nil {
			raw = append(raw, b)
		}
	}
	for _, b := range raw {
		var creds claudeCredentials
		if json.Unmarshal(b, &creds) == nil && creds.OAuth.AccessToken != "" {
			return creds, true
		}
	}
	return claudeCredentials{}, false
}
