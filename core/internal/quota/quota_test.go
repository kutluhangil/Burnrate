package quota

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func server(t *testing.T, status int, body string, check func(*http.Request)) string {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if check != nil {
			check(r)
		}
		w.WriteHeader(status)
		_, _ = w.Write([]byte(body))
	}))
	t.Cleanup(srv.Close)
	return srv.URL
}

func TestClaudeWindows(t *testing.T) {
	dir := t.TempDir()
	creds := `{"claudeAiOauth":{"accessToken":"tok","expiresAt":4102444800000,"subscriptionType":"max"}}`
	_ = os.WriteFile(filepath.Join(dir, ".credentials.json"), []byte(creds), 0o600)
	url := server(t, 200, `{"five_hour":{"utilization":42,"resets_at":"2026-12-03T17:00:00Z"},
		"seven_day":{"utilization":1,"utilization_precise":0.6,"resets_at":"2026-12-08T09:00:00.104883+00:00"},"seven_day_opus":null,"limits":[{"kind":"session"}]}`, func(r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer tok" || r.Header.Get("anthropic-beta") == "" {
			t.Errorf("headers %v", r.Header)
		}
	})
	c := &Claude{URL: url, Dirs: []string{dir}, Now: time.Now}
	p := c.Fetch(context.Background())
	if p.State != StateOK || p.Plan != "max" || len(p.Windows) != 2 {
		t.Fatalf("%+v", p)
	}
	if p.Windows[0].ID != "session" || p.Windows[0].UsedPercent != 42 || p.Windows[1].UsedPercent != 0.6 || p.Windows[1].ResetsAt == nil {
		t.Fatalf("windows %+v", p.Windows)
	}
}

func TestClaudeExpiredAndMissing(t *testing.T) {
	dir := t.TempDir()
	_ = os.WriteFile(filepath.Join(dir, ".credentials.json"),
		[]byte(`{"claudeAiOauth":{"accessToken":"tok","expiresAt":1000}}`), 0o600)
	called := false
	url := server(t, 200, `{}`, func(*http.Request) { called = true })
	if p := (&Claude{URL: url, Dirs: []string{dir}, Now: time.Now}).Fetch(context.Background()); p.State != StateExpired || called {
		t.Fatalf("expired sign-in must not be sent: %+v called=%v", p, called)
	}
	if p := (&Claude{URL: url, Dirs: []string{t.TempDir()}, Now: time.Now}).Fetch(context.Background()); p.State != StateMissing {
		t.Fatalf("%+v", p)
	}
	seenCtx := false
	c := &Claude{
		URL:  url,
		Dirs: []string{t.TempDir()},
		Now:  time.Now,
		FromSystem: func(ctx context.Context) ([]byte, error) {
			seenCtx = ctx != nil
			return nil, os.ErrNotExist
		},
	}
	_ = c.Fetch(context.Background())
	if !seenCtx {
		t.Fatal("FromSystem did not receive context")
	}
}

func TestCodexWindowsAndRateLimit(t *testing.T) {
	auth := filepath.Join(t.TempDir(), "auth.json")
	_ = os.WriteFile(auth, []byte(`{"tokens":{"access_token":"a","account_id":"acc"}}`), 0o600)
	url := server(t, 200, `{"plan_type":"plus","rate_limit":{
		"primary_window":{"used_percent":1,"limit_window_seconds":18000,"reset_at":1796400000},
		"secondary_window":{"used_percent":70,"limit_window_seconds":604800,"reset_at":1796900000}}}`, func(r *http.Request) {
		if r.Header.Get("ChatGPT-Account-Id") != "acc" {
			t.Errorf("account header missing")
		}
	})
	p := (&Codex{URL: url, Auth: auth}).Fetch(context.Background())
	if p.State != StateOK || p.Plan != "plus" || len(p.Windows) != 2 || p.Windows[0].UsedPercent != 1 || p.Windows[1].ID != "weekly" {
		t.Fatalf("%+v", p)
	}
	limited := server(t, 429, ``, nil)
	if p := (&Codex{URL: limited, Auth: auth}).Fetch(context.Background()); p.State != StateLimited {
		t.Fatalf("%+v", p)
	}
}

func TestAntigravityParse(t *testing.T) {
	out := []byte(`{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
		{"name":"Gemini Models","buckets":[
			{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.35,"reset_time":"2026-12-08T09:05:47Z"},
			{"id":"gemini-5h","window":"5h","remaining_fraction":0.995,"reset_time":"2026-12-03T20:20:19Z"}]},
		{"name":"Claude and GPT models","buckets":[
			{"id":"3p-5h","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}]}}}`)
	p := parseAgy(out)
	if p.State != StateOK || len(p.Windows) != 3 {
		t.Fatalf("%+v", p)
	}
	if w := p.Windows[0]; w.UsedPercent < 64.9 || w.UsedPercent > 65.1 || w.ResetsAt == nil {
		t.Fatalf("weekly %+v", w)
	}
	if w := p.Windows[1]; w.UsedPercent > 1 {
		t.Fatalf("0.5 %% must stay 0.5 %%: %+v", w)
	}
	if p.Windows[2].ResetsAt != nil {
		t.Fatal("epoch reset means none")
	}
}

func TestAntigravityNeedsSignInAndPausesAfterFailure(t *testing.T) {
	runs := 0
	clock := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	a := &Antigravity{Now: func() time.Time { return clock }, SignedIn: func() bool { return false }, Binary: func() (string, error) { runs++; return "/usr/bin/false", nil }}
	if p := a.Fetch(context.Background()); p.State != StateMissing {
		t.Fatalf("no sign-in must not run agy: %+v", p)
	}
	a.SignedIn = func() bool { return true }
	if p := a.Fetch(context.Background()); p.State != StateError {
		t.Fatalf("%+v", p)
	}
	before := runs
	if p := a.Fetch(context.Background()); p.State != StateError || runs != before {
		t.Fatalf("a failed agy must pause: %+v runs %d→%d", p, before, runs)
	}
	clock = clock.Add(agyRetryAfter + time.Second)
	if a.Fetch(context.Background()); runs == before {
		t.Fatal("after the pause agy must be tried again")
	}
}

func TestAgyKeyringSaved(t *testing.T) {
	answer := func(out string, err error) func(context.Context) ([]byte, error) {
		return func(context.Context) ([]byte, error) { return []byte(out), err }
	}
	cases := []struct {
		name string
		out  string
		err  error
		want bool
	}{
		{"kde wallet", "([objectpath '/org/freedesktop/secrets/collection/kdewallet/7'], @ao [])\n", nil, true},
		{"gnome keyring, locked", "(@ao [], [objectpath '/org/freedesktop/secrets/collection/login/3'])\n", nil, true},
		{"no item", "(@ao [], @ao [])\n", nil, false},
		{"no gdbus or no secret service", "", errors.New("exec: \"gdbus\": executable file not found"), false},
	}
	for _, c := range cases {
		if got := agyKeyringSaved(answer(c.out, c.err)); got != c.want {
			t.Errorf("%s: got %v, want %v", c.name, got, c.want)
		}
	}
}
