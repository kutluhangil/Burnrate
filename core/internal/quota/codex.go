package quota

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"time"
)

// Codex reads the ChatGPT plan's Codex windows from chatgpt.com/backend-api/wham/usage, the
// endpoint the Codex CLI calls, with the sign-in in $CODEX_HOME/auth.json.
type Codex struct {
	URL  string
	Auth string // path of auth.json
}

func NewCodex() *Codex {
	home := os.Getenv("CODEX_HOME")
	if home == "" {
		h, _ := os.UserHomeDir()
		home = filepath.Join(h, ".codex")
	}
	return &Codex{URL: "https://chatgpt.com/backend-api/wham/usage", Auth: filepath.Join(home, "auth.json")}
}

func (*Codex) ID() string { return "codex" }

type codexWindow struct {
	UsedPercent        float64 `json:"used_percent"`
	LimitWindowSeconds int64   `json:"limit_window_seconds"`
	ResetAt            int64   `json:"reset_at"`
}

type codexUsage struct {
	PlanType  string `json:"plan_type"`
	RateLimit *struct {
		Primary   *codexWindow `json:"primary_window"`
		Secondary *codexWindow `json:"secondary_window"`
	} `json:"rate_limit"`
}

func (c *Codex) Fetch(ctx context.Context) Provider {
	raw, err := os.ReadFile(c.Auth)
	if err != nil {
		return Provider{State: StateMissing}
	}
	var auth struct {
		Tokens struct {
			AccessToken string `json:"access_token"`
			AccountID   string `json:"account_id"`
		} `json:"tokens"`
	}
	if json.Unmarshal(raw, &auth) != nil || auth.Tokens.AccessToken == "" {
		return Provider{State: StateMissing} // signed in with an API key: no plan limits
	}
	headers := map[string]string{"Authorization": "Bearer " + auth.Tokens.AccessToken}
	if auth.Tokens.AccountID != "" {
		headers["ChatGPT-Account-Id"] = auth.Tokens.AccountID
	}
	var body codexUsage
	if err := getJSON(ctx, c.URL, headers, &body); err != nil {
		return failed(err)
	}
	p := Provider{State: StateOK, Plan: body.PlanType}
	if body.RateLimit != nil {
		for _, w := range []*codexWindow{body.RateLimit.Primary, body.RateLimit.Secondary} {
			if w != nil {
				p.Windows = append(p.Windows, codexWindowOf(w))
			}
		}
	}
	return p
}

func codexWindowOf(w *codexWindow) Window {
	const day = 24 * 3600
	id, label := "window", "Limit"
	switch s := w.LimitWindowSeconds; {
	case s > 0 && s <= 6*3600:
		id, label = "session", "5-hour session"
	case s >= 6*day && s <= 8*day:
		id, label = "weekly", "Week"
	case s >= 25*day:
		id, label = "monthly", "Month"
	}
	win := Window{ID: id, Label: label, UsedPercent: percent(w.UsedPercent)}
	if w.ResetAt > 0 && w.ResetAt < 253_402_300_800 { // later than year 9999 is no date JSON can carry
		t := time.Unix(w.ResetAt, 0).UTC()
		win.ResetsAt = &t
	}
	return win
}
