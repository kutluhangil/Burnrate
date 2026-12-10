package main

import (
	"bytes"
	"context"
	"encoding/json"
	"image/png"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestPreferencesNormalizeAndFlags(t *testing.T) {
	path := filepath.Join(t.TempDir(), "settings.json")
	if p := loadPreferences(path); p.Currency != "USD" || p.Character != "claude" || !p.RefreshPrices {
		t.Fatalf("defaults: %+v", p)
	}
	raw := `{"currency":"GBP","character":"cat","disabled":["codex","nope","codex","claude"],"daily_budget":-3,"show_quotas":true}`
	if err := os.WriteFile(path, []byte(raw), 0o644); err != nil {
		t.Fatal(err)
	}
	p := loadPreferences(path)
	if p.Currency != "USD" || p.Character != "claude" || p.DailyBudget != 0 || !p.ShowWorkingText || p.ShowWorkingTimer {
		t.Fatalf("unknown values kept: %+v", p)
	}
	if !slices.Equal(p.Disabled, []string{"claude", "codex"}) {
		t.Fatalf("disabled = %v", p.Disabled)
	}
	if got := strings.Join(p.coreFlags(), " "); got != "--disable claude,codex --no-fx --quotas" {
		t.Fatalf("flags = %q", got)
	}
	p.Currency, p.RefreshPrices, p.Quotas, p.Disabled = "TRY", false, false, nil
	if got := strings.Join(p.coreFlags(), " "); got != "--offline" {
		t.Fatalf("flags = %q", got)
	}
	p.Character, p.ShowWorkingText, p.ShowWorkingTimer = "none", false, true
	if err := p.save(path); err != nil {
		t.Fatal(err)
	}
	if back := loadPreferences(path); back.Currency != "TRY" || back.RefreshPrices || back.Character != "none" || back.ShowWorkingText || !back.ShowWorkingTimer {
		t.Fatalf("round trip: %+v", back)
	}
}

func testSnapshot(t *testing.T) *snapshot {
	t.Helper()
	var s snapshot
	raw := `{"periods":{"today":{"start":"2026-12-03","cost":9.5,"tokens":{"total":1200}},
		"month":{"start":"2026-12-01","cost":40,"tokens":{"total":5}}},
		"daily":[{"date":"2026-12-03","providers":{"codex":{"cost":1.23456,"tokens":10,"active_s":95},
		"claude":{"cost":8.26544,"tokens":1190,"active_s":3600}}}],
		"fx":{"date":"2026-12-03","rates":{"TRY":42.5}}}`
	if err := json.Unmarshal([]byte(raw), &s); err != nil {
		t.Fatal(err)
	}
	return &s
}

func TestBudgetAlertsOncePerPeriod(t *testing.T) {
	path := filepath.Join(t.TempDir(), "budget.json")
	s := testSnapshot(t)
	due := newBudgetWatcher(path).check(s, 10, 40)
	if len(due) != 2 || due[0].Level != 80 || due[1].Level != 100 {
		t.Fatalf("due = %+v", due)
	}
	if again := newBudgetWatcher(path).check(s, 10, 40); len(again) != 0 {
		t.Fatalf("repeated after restart: %+v", again)
	}
	p := s.Periods["today"]
	p.Cost = 11
	s.Periods["today"] = p
	if up := newBudgetWatcher(path).check(s, 10, 40); len(up) != 1 || up[0].Level != 100 {
		t.Fatalf("100 %% after 80 %%: %+v", up)
	}
	if none := newBudgetWatcher(filepath.Join(t.TempDir(), "b.json")).check(s, 0, 0); len(none) != 0 {
		t.Fatalf("no limits: %+v", none)
	}
}

func TestDailyCSV(t *testing.T) {
	want := "date,tool,cost_usd,tokens,active_minutes\n2026-12-03,claude,8.2654,1190,60\n2026-12-03,codex,1.2346,10,2\n"
	if got := dailyCSV(testSnapshot(t)); got != want {
		t.Fatalf("csv:\n%s", got)
	}
}

func TestMoneyTokensAndCurrency(t *testing.T) {
	s := testSnapshot(t)
	p := defaultPreferences()
	if code, rate := display(p, s); code != "USD" || rate != 1 {
		t.Fatal(code, rate)
	}
	p.Currency = "TRY"
	if code, rate := display(p, s); code != "TRY" || rate != 42.5 {
		t.Fatal(code, rate)
	}
	p.ManualRates["TRY"] = 40
	if _, rate := display(p, s); rate != 40 {
		t.Fatal(rate)
	}
	p.Currency = "EUR"
	if code, _ := display(p, s); code != "USD" {
		t.Fatal("no EUR rate should fall back to USD")
	}
	cases := map[string]string{
		money(12.4, 1, "USD", "en"):    "$12.40",
		money(1523.4, 1, "USD", "en"):  "$1,523",
		money(1523.4, 2, "TRY", "tr"):  "₺3.047",
		money(12.345, 1, "EUR", "tr"):  "€12,35",
		money(1234567, 1, "USD", "en"): "$1,234,567",
		tokens(999, "en"):              "999",
		tokens(1200, "en"):             "1.2K",
		tokens(34_000_000, "en"):       "34M",
		tokens(150_000_000, "en"):      "150M",
		tokens(1_500_000_000, "tr"):    "1,5B",
	}
	for got, want := range cases {
		if got != want {
			t.Errorf("got %q, want %q", got, want)
		}
	}
}

func TestReadEventsSkipsNoise(t *testing.T) {
	in := "warning: not json\n{\"type\":\"activity\",\"sessions\":[{\"provider\":\"claude\",\"project\":\"x\",\"state\":\"working\",\"started_at\":\"2026-12-03T10:00:00Z\",\"branch\":\"main\",\"client\":\"cli\"}]}\n{}\n{\"type\":\"done\",\"provider\":\"codex\",\"duration_s\":130}\n"
	var got []event
	readEvents(strings.NewReader(in), func(e event) { got = append(got, e) })
	if len(got) != 2 || got[0].Type != "activity" || got[0].Sessions[0].State != "working" || got[1].DurationS != 130 {
		t.Fatalf("events = %+v", got)
	}
	if s := got[0].Sessions[0]; s.Branch != "main" || s.Client != "cli" {
		t.Fatalf("branch/client = %q/%q", s.Branch, s.Client)
	}
	if !json.Valid(got[1].raw) {
		t.Fatal("raw line not kept")
	}
}

type recorder struct {
	mu     sync.Mutex
	events []event
	errs   []error
}

func (r *recorder) coreEvent(e event) { r.mu.Lock(); r.events = append(r.events, e); r.mu.Unlock() }
func (r *recorder) coreFailed(err error) {
	r.mu.Lock()
	r.errs = append(r.errs, err)
	r.mu.Unlock()
}

func TestCoreRunsAndStopsOnClosedPipe(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("uses a shell script as the core")
	}
	dir := t.TempDir()
	flagsFile := filepath.Join(dir, "flags")
	script := filepath.Join(dir, "core")
	body := "#!/bin/sh\necho \"$@\" > " + flagsFile + "\necho '{\"type\":\"snapshot\",\"periods\":{}}'\ncat > /dev/null\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	rec := &recorder{}
	c := &core{binary: script, handler: rec}
	c.start([]string{"--no-fx"})
	deadline := time.Now().Add(5 * time.Second)
	for {
		rec.mu.Lock()
		n := len(rec.events)
		rec.mu.Unlock()
		if n > 0 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("no event from the core")
		}
		time.Sleep(20 * time.Millisecond)
	}
	done := make(chan struct{})
	go func() { c.stop(); close(done) }()
	select {
	case <-done:
	case <-time.After(6 * time.Second):
		t.Fatal("stop did not end the core")
	}
	flags, _ := os.ReadFile(flagsFile)
	if strings.TrimSpace(string(flags)) != "watch --exit-on-eof --no-fx" {
		t.Fatalf("flags = %q", flags)
	}
	if len(rec.errs) != 0 {
		t.Fatalf("errors: %v", rec.errs)
	}

	missing := &recorder{}
	(&core{handler: missing}).loop(t.Context(), nil)
	if len(missing.errs) != 1 || missing.errs[0] != errNoCore {
		t.Fatalf("missing core: %v", missing.errs)
	}
}

func TestIconsRender(t *testing.T) {
	for _, kind := range characters {
		for _, working := range []bool{false, true} {
			img, err := png.Decode(bytes.NewReader(renderIcon(kind, 0.25, working, "claude", 32)))
			if err != nil {
				t.Fatal(kind, err)
			}
			if b := img.Bounds(); b.Dx() != 32 || b.Dy() != 32 {
				t.Fatal(kind, b)
			}
			opaque := 0
			for y := 0; y < 32; y++ {
				for x := 0; x < 32; x++ {
					if _, _, _, a := img.At(x, y).RGBA(); a > 0 {
						opaque++
					}
				}
			}
			if opaque < 30 {
				t.Fatalf("%s working=%v draws almost nothing (%d px)", kind, working, opaque)
			}
		}
	}
	if id, frames, fps := spriteClipInfo(true, "claude"); id != "claude" || frames != 43 || fps != 12 {
		t.Fatalf("working clip = %q %d %.1f", id, frames, fps)
	}
	if id, frames, fps := spriteClipInfo(false, "claude"); id != "claude-sleep" || frames != 43 || fps != 12 {
		t.Fatalf("idle clip = %q %d %.1f", id, frames, fps)
	}
}

func TestWorkingStatusAndClock(t *testing.T) {
	if len(enWorkingVerbs) != 40 || len(trWorkingVerbs) != 40 {
		t.Fatalf("unexpected verb counts: %d %d", len(enWorkingVerbs), len(trWorkingVerbs))
	}
	start := time.Unix(100, 0)
	v1 := workingVerb(start, start.Add(time.Second), "tr")
	v2 := workingVerb(start, start.Add(5*time.Second), "tr")
	if v1 == v2 {
		t.Fatalf("verb did not rotate: %q", v1)
	}
	if got := elapsedClock(42 * time.Second); got != "0:42" {
		t.Fatalf("elapsedClock(42s) = %q", got)
	}
	if got := elapsedClock(3725 * time.Second); got != "1:02:05" {
		t.Fatalf("elapsedClock(3725s) = %q", got)
	}
	p := defaultPreferences()
	p.ShowWorkingTimer = true
	if got := workingSuffix(p, start, start.Add(42*time.Second), "tr"); got != workingVerb(start, start.Add(42*time.Second), "tr")+" 0:42" {
		t.Fatalf("workingSuffix = %q", got)
	}
}

func TestUpdateCheck(t *testing.T) {
	body := `{"tag_name":"v0.3.0","html_url":"https://github.com/kutluhangil/Burnrate/releases/tag/v0.3.0","assets":[` +
		`{"name":"Burnrate-0.3.0-windows-amd64-setup.exe","browser_download_url":"https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0/Burnrate-0.3.0-windows-amd64-setup.exe"},` +
		`{"name":"Burnrate-0.3.0-windows-arm64-setup.exe","browser_download_url":"https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0/Burnrate-0.3.0-windows-arm64-setup.exe"}]}`
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write([]byte(body))
	}))
	defer srv.Close()

	got := checkLatestRelease(context.Background(), "0.2.0", "arm64", srv.URL)
	if got.State != "available" || got.Version != "0.3.0" || !strings.HasSuffix(got.DownloadURL, "windows-arm64-setup.exe") {
		t.Fatalf("arm64 available = %+v", got)
	}
	gotAMD := checkLatestRelease(context.Background(), "0.2.0", "amd64", srv.URL)
	if gotAMD.State != "available" || !strings.HasSuffix(gotAMD.DownloadURL, "windows-amd64-setup.exe") {
		t.Fatalf("amd64 available = %+v", gotAMD)
	}
	same := checkLatestRelease(context.Background(), "0.3.0", "arm64", srv.URL)
	if same.State != "up_to_date" {
		t.Fatalf("same = %+v", same)
	}
	if !isNewerVersion("0.10.0", "0.9.9") || isNewerVersion("0.2.0", "0.2.0") {
		t.Fatal("version comparison broken")
	}
	if _, ok := parseRelease([]byte(`{"tag_name":"v1.0","html_url":"http://insecure"}`)); ok {
		t.Fatal("accepted non-https release")
	}
	if _, ok := parseRelease([]byte(`{"tag_name":"v1.0","html_url":"https://evil.example/rel"}`)); ok {
		t.Fatal("accepted non-github release")
	}
	mixed, ok := parseRelease([]byte(`{"tag_name":"v1.0","html_url":"https://github.com/kutluhangil/Burnrate/releases/tag/v1.0","assets":[{"name":"x.exe","browser_download_url":"https://evil.example/x.exe"}]}`))
	if !ok || len(mixed.Assets) != 0 {
		t.Fatalf("evil asset not filtered: ok=%v assets=%+v", ok, mixed.Assets)
	}
}

func TestStateAndCoreEventRace(t *testing.T) {
	a := &App{
		path:     filepath.Join(t.TempDir(), "settings.json"),
		prefs:    defaultPreferences(),
		problems: map[string]string{},
		budget:   newBudgetWatcher(filepath.Join(t.TempDir(), "budget.json")),
		wake:     make(chan struct{}, 1),
	}
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		for i := 0; i < 100; i++ {
			a.coreEvent(event{Type: "error", Source: "codex", Message: "err"})
			a.coreEvent(event{Type: "activity", Sessions: []session{{Provider: "claude", Project: "P", State: "working", StartedAt: time.Now()}}})
		}
	}()
	go func() {
		defer wg.Done()
		for i := 0; i < 100; i++ {
			st := a.State()
			if _, err := json.Marshal(st); err != nil {
				t.Error(err)
			}
		}
	}()
	wg.Wait()
}

// Every text the window or the tray translates has a Turkish entry.
func TestTranslationsComplete(t *testing.T) {
	js, err := frontend.ReadFile("frontend/app.js")
	if err != nil {
		t.Fatal(err)
	}
	src := string(js)
	keys := map[string]bool{"m": true, "h": true}
	for _, m := range regexp.MustCompile(`\bt\("((?:[^"\\]|\\.)*)"`).FindAllStringSubmatch(src, -1) {
		keys[m[1]] = true
	}
	for _, name := range []string{"PERIODS", "WINDOW_NAMES", "SHORT_WINDOWS", "TILE_NAMES", "KIND_BADGE"} {
		block := regexp.MustCompile(`const ` + name + ` = \{([\s\S]*?)\};`).FindStringSubmatch(src)[1]
		for _, m := range regexp.MustCompile(`:\s*"([^"]+)"`).FindAllStringSubmatch(block, -1) {
			keys[m[1]] = true
		}
	}
	tabs := regexp.MustCompile(`const TABS = (\[[\s\S]*?\]);`).FindStringSubmatch(src)[1]
	for _, m := range regexp.MustCompile(`\["\w+", "([^"]+)"\]`).FindAllStringSubmatch(tabs, -1) {
		keys[m[1]] = true
	}
	for _, f := range []string{"app.go", "tray.go", "extras.go"} {
		data, _ := os.ReadFile(f)
		for _, m := range regexp.MustCompile(`tr\(lang, "((?:[^"\\]|\\.)*)"\)`).FindAllStringSubmatch(string(data), -1) {
			keys[m[1]] = true
		}
		for _, m := range regexp.MustCompile(`"(?:today|month)#\d+": "([^"]+)"`).FindAllStringSubmatch(string(data), -1) {
			keys[m[1]] = true
		}
	}
	for k := range keys {
		if translations[k] == "" {
			t.Errorf("no Turkish for %q", k)
		}
	}
	if len(keys) < 100 {
		t.Fatalf("only %d texts found; the scan is broken", len(keys))
	}
}
