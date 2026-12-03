// Package quota reads the subscription limits of the tools, only when the user turns quotas on:
// Claude and Codex through the same endpoints their own CLIs call, with the sign-in those CLIs
// stored (read, never refreshed, never written, never kept), and Antigravity through its own
// CLI's /usage command. Nothing else leaves the machine.
package quota

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"time"
)

// Provider states.
const (
	StateOK      = "ok"
	StateMissing = "missing" // not signed in on this machine, or the CLI is not installed
	StateExpired = "expired" // the stored sign-in has expired; the tool renews it on next use
	StateLimited = "limited" // the endpoint asked to slow down; the last values stay
	StateError   = "error"
)

// Window is one limit: how much of it is used and when it starts over.
type Window struct {
	ID          string     `json:"id"`    // session, weekly, weekly_opus, …
	Label       string     `json:"label"` // as the tool names it, for windows the apps do not know
	UsedPercent float64    `json:"used_percent"`
	ResetsAt    *time.Time `json:"resets_at"`
}

// Provider is one tool's limits.
type Provider struct {
	ID      string   `json:"id"`
	State   string   `json:"state"`
	Error   string   `json:"error,omitempty"`
	Plan    string   `json:"plan,omitempty"`
	Windows []Window `json:"windows"`
}

// Report is the "quota" event.
type Report struct {
	Type      string     `json:"type"`
	FetchedAt time.Time  `json:"fetched_at"`
	Providers []Provider `json:"providers"`
}

// Fetcher reads one tool's limits.
type Fetcher interface {
	ID() string
	Fetch(ctx context.Context) Provider
}

// Default returns the fetchers for this machine, in display order.
func Default() []Fetcher {
	return []Fetcher{NewClaude(), NewCodex(), NewAntigravity()}
}

// Fetch asks every fetcher once, in parallel.
func Fetch(ctx context.Context, fetchers []Fetcher, now time.Time) Report {
	out := make([]Provider, len(fetchers))
	done := make(chan struct{})
	for i, f := range fetchers {
		go func() {
			out[i] = f.Fetch(ctx)
			out[i].ID = f.ID()
			if out[i].Windows == nil {
				out[i].Windows = []Window{}
			}
			done <- struct{}{}
		}()
	}
	for range fetchers {
		<-done
	}
	return Report{Type: "quota", FetchedAt: now, Providers: out}
}

var client = &http.Client{Timeout: 15 * time.Second}

var errLimited = errors.New("rate limited")
var errExpired = errors.New("sign-in expired")

// getJSON sends a GET with headers and decodes a JSON body into v.
func getJSON(ctx context.Context, url string, headers map[string]string, v any) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	for k, val := range headers {
		req.Header.Set(k, val)
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("User-Agent", "usageai-bar")
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	switch {
	case resp.StatusCode == http.StatusTooManyRequests:
		return errLimited
	case resp.StatusCode == http.StatusUnauthorized:
		return errExpired
	case resp.StatusCode != http.StatusOK:
		return fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	return json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(v)
}

// failed turns an error into a provider state.
func failed(err error) Provider {
	switch {
	case errors.Is(err, errLimited):
		return Provider{State: StateLimited, Error: "the service asked to wait; trying again later"}
	case errors.Is(err, errExpired):
		return Provider{State: StateExpired, Error: "sign-in expired; using the tool once renews it"}
	default:
		return Provider{State: StateError, Error: err.Error()}
	}
}

// percent clamps a 0–100 value. (Guessing 0–1 fractions would read 1 % as 100 %.)
func percent(v float64) float64 { return min(max(v, 0), 100) }
