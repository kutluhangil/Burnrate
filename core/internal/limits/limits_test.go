package limits

import (
	"bufio"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

const fixtures = "../../testdata/quotadeck"

// copyTo places fixture files under dir/rel, giving each the modification time mod.
func copyTo(t *testing.T, dir, rel string, mod time.Time, fixture ...string) string {
	t.Helper()
	path := filepath.Join(dir, rel)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	var data []byte
	for _, f := range fixture {
		b, err := os.ReadFile(filepath.Join(fixtures, f))
		if err != nil {
			t.Fatal(err)
		}
		data = append(data, b...)
		if len(b) > 0 && b[len(b)-1] != '\n' {
			data = append(data, '\n')
		}
	}
	if err := os.WriteFile(path, data, 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.Chtimes(path, mod, mod); err != nil {
		t.Fatal(err)
	}
	return path
}

func find(ls []model.Limit, id string) (model.Limit, bool) {
	for _, l := range ls {
		if l.ID == id {
			return l, true
		}
	}
	return model.Limit{}, false
}

func TestWindowClassifiesByLength(t *testing.T) {
	cases := []struct {
		minutes int
		id      string
		label   string
	}{
		{299, "session", "5 hours"},
		{300, "session", "5 hours"},
		{10080, "weekly", "7 days"},
		{43200, "monthly", "30 days"},
		{1440, "m1440", "1 days"},
		{720, "m720", "12 hours"},
	}
	for _, c := range cases {
		w := Window(c.minutes, 150, nil)
		if w.ID != c.id || w.Label != c.label || w.UsedPercent != 100 {
			t.Errorf("Window(%d) = %s %q %v, want %s %q 100", c.minutes, w.ID, w.Label, w.UsedPercent, c.id, c.label)
		}
	}
}

func TestCodexReadsNewestWindowByLength(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 26, 0, 0, 0, 0, time.UTC)
	copyTo(t, dir, "2026/07/19/rollout-a.jsonl", now.Add(-48*time.Hour), "codex/token_count_go_monthly.jsonl")
	copyTo(t, dir, "2026/07/25/rollout-b.jsonl", now.Add(-time.Hour),
		"codex/synthetic_both_windows.jsonl", "codex/token_count_null_info.jsonl", "codex/synthetic_noise.jsonl")
	r := New(Options{CodexRoots: []string{dir}})
	l, ok := find(r.Read(now), model.Codex)
	if !ok {
		t.Fatal("no codex reading")
	}
	if l.Plan != "plus" || l.Source != model.LimitLogs || len(l.Windows) != 2 {
		t.Fatalf("got %+v", l)
	}
	s, w := l.Windows[0], l.Windows[1]
	if s.ID != "session" || s.UsedPercent != 41.5 || w.ID != "weekly" || w.UsedPercent != 68 {
		t.Fatalf("windows %+v %+v", s, w)
	}
	if s.Confidence != model.Stale { // 1785007800 is 2026-07-25T19:30Z, before now
		t.Errorf("session confidence %s, want stale", s.Confidence)
	}
	if w.Confidence != model.Measured || w.ResetsAt.Unix() != 1785594976 {
		t.Errorf("weekly %+v", w)
	}
}

func TestCodexSkipsRecordsWithoutWindow(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 26, 0, 0, 0, 0, time.UTC)
	copyTo(t, dir, "rollout-old.jsonl", now.Add(-72*time.Hour), "codex/token_count_plus.jsonl")
	copyTo(t, dir, "rollout-new.jsonl", now.Add(-time.Hour),
		"codex/token_count_premium_no_window.jsonl", "codex/synthetic_reemitted_record.jsonl")
	l, ok := find(New(Options{CodexRoots: []string{dir}}).Read(now), model.Codex)
	if !ok || len(l.Windows) != 1 || l.Windows[0].ID != "weekly" || l.Windows[0].UsedPercent != 0 {
		t.Fatalf("got %+v %v", l, ok)
	}
}

func TestCodexPassesOverRolloutsWithoutReading(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 26, 0, 0, 0, 0, time.UTC)
	copyTo(t, dir, "rollout-read.jsonl", now.Add(-10*24*time.Hour), "codex/token_count_plus.jsonl")
	for i := range 8 {
		copyTo(t, dir, fmt.Sprintf("rollout-empty-%d.jsonl", i), now.Add(-time.Duration(i)*time.Hour), "codex/session_meta.jsonl")
	}
	copyTo(t, dir, "rollout-too-old.jsonl", now.Add(-40*24*time.Hour), "codex/synthetic_both_windows.jsonl")
	l, ok := find(New(Options{CodexRoots: []string{dir}}).Read(now), model.Codex)
	if !ok || len(l.Windows) != 1 || l.Plan != "plus" {
		t.Fatalf("got %+v %v", l, ok)
	}
	if _, ok := find(New(Options{CodexRoots: []string{dir}}).Read(now.Add(30*24*time.Hour)), model.Codex); ok {
		t.Fatal("read a rollout older than any window")
	}
}

func TestCodexMonthlyInPrimarySlot(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 20, 0, 0, 0, 0, time.UTC)
	copyTo(t, dir, "rollout-x.jsonl", now, "codex/token_count_go_monthly.jsonl")
	l, _ := find(New(Options{CodexRoots: []string{dir}}).Read(now), model.Codex)
	if len(l.Windows) != 1 || l.Windows[0].ID != "monthly" || l.Plan != "go" {
		t.Fatalf("got %+v", l)
	}
}

func TestCodexReadsPastTheTail(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 26, 0, 0, 0, 0, time.UTC)
	path := copyTo(t, dir, "rollout-big.jsonl", now, "codex/token_count_plus.jsonl")
	f, err := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0)
	if err != nil {
		t.Fatal(err)
	}
	w := bufio.NewWriter(f)
	filler := `{"timestamp":"2026-07-25T15:00:00.000Z","type":"response_item","payload":{"type":"other"}}` + "\n"
	for written := 0; written < codexTail+4096; written += len(filler) {
		_, _ = w.WriteString(filler)
	}
	_ = w.Flush()
	_ = f.Close()
	if l, ok := find(New(Options{CodexRoots: []string{dir}}).Read(now), model.Codex); !ok || l.Plan != "plus" {
		t.Fatalf("got %+v %v", l, ok)
	}
}

func TestAntigravityExhaustionsUntilReset(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 11, 3, 4, 0, 0, 0, time.UTC)
	copyTo(t, dir, "antigravity/log/cli-1.log", now.Add(-time.Hour), "antigravity/cli-quota.log")
	r := New(Options{AntigravityGlobs: []string{filepath.Join(dir, "antigravity*", "log", "cli-*.log")}})
	l, ok := find(r.Read(now), model.Antigravity)
	if !ok || len(l.Windows) != 2 {
		t.Fatalf("got %+v %v", l, ok)
	}
	if l.Windows[0].ID != "model:gemini-3.1-flash-image" || l.Windows[1].ID != "model:gemini-3.8-pro-high" ||
		l.Windows[0].UsedPercent != 100 || l.Windows[1].Label != "gemini-3.8-pro-high" {
		t.Fatalf("windows %+v", l.Windows)
	}
	// After 04:10 the pro model is back; after 04:38 both are.
	if l, _ := find(r.Read(now.Add(20*time.Minute)), model.Antigravity); len(l.Windows) != 1 {
		t.Fatalf("at 04:20 %+v", l.Windows)
	}
	if _, ok := find(r.Read(now.Add(time.Hour)), model.Antigravity); ok {
		t.Fatal("still exhausted after both resets")
	}
}

func TestAntigravityIgnoresOldLogs(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 11, 3, 4, 0, 0, 0, time.UTC)
	copyTo(t, dir, "antigravity/log/cli-1.log", now.Add(-9*24*time.Hour), "antigravity/cli-quota.log")
	r := New(Options{AntigravityGlobs: []string{filepath.Join(dir, "antigravity*", "log", "cli-*.log")}})
	if _, ok := find(r.Read(now), model.Antigravity); ok {
		t.Fatal("read a log older than any window")
	}
}

func TestCopilotQuotaExceededThisMonthOnly(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 20, 12, 0, 0, 0, time.UTC)
	copyTo(t, dir, "s1/events.jsonl", now, "copilot/session_start.jsonl", "copilot/session_error_context_limit.jsonl",
		"copilot/session_error_quota_exceeded.jsonl", "copilot/synthetic_noise.jsonl")
	r := New(Options{CopilotRoot: dir})
	l, ok := find(r.Read(now), model.Copilot)
	if !ok || len(l.Windows) != 1 {
		t.Fatalf("got %+v %v", l, ok)
	}
	w := l.Windows[0]
	if w.ID != "monthly" || w.UsedPercent != 100 || !w.ResetsAt.Equal(time.Date(2026, 8, 1, 0, 0, 0, 0, time.UTC)) {
		t.Fatalf("window %+v", w)
	}
	if want := time.Date(2026, 7, 12, 19, 2, 47, 458e6, time.UTC); !l.ObservedAt.Equal(want) {
		t.Errorf("observed %v, want %v", l.ObservedAt, want)
	}
	if _, ok := find(r.Read(time.Date(2026, 8, 1, 0, 0, 1, 0, time.UTC)), model.Copilot); ok {
		t.Fatal("last month's exhaustion carried past the reset")
	}
}

func TestCopilotContextLimitIsNotQuota(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 20, 12, 0, 0, 0, time.UTC)
	copyTo(t, dir, "s1/events.jsonl", now, "copilot/session_error_context_limit.jsonl")
	if _, ok := find(New(Options{CopilotRoot: dir}).Read(now), model.Copilot); ok {
		t.Fatal("a context_limit error read as quota")
	}
}

func TestMergeKeepsWindowsThePayloadLeavesOut(t *testing.T) {
	f, err := os.Open(filepath.Join(fixtures, "claude/synthetic_statusline_partial.jsonl"))
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	first, err := os.ReadFile(filepath.Join(fixtures, "claude/statusline_reading.jsonl"))
	if err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 7, 25, 22, 10, 0, 0, time.UTC)
	s, changed := Merge(StatusLine{}, first, now)
	if !changed || s.Version != "2.1.220" {
		t.Fatalf("first reading not kept: %+v", s)
	}
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		now = now.Add(5 * time.Minute)
		s, _ = Merge(s, sc.Bytes(), now)
	}
	l := s.limit(model.LimitStatusLine, now)
	if len(l.Windows) != 2 {
		t.Fatalf("got %+v", l)
	}
	if l.Windows[0].ID != "session" || l.Windows[0].UsedPercent != 44 ||
		l.Windows[1].ID != "weekly" || l.Windows[1].UsedPercent != 96 {
		t.Fatalf("windows %+v", l.Windows)
	}
	if want := time.Date(2026, 7, 25, 22, 15, 0, 0, time.UTC); !s.At.Equal(want) {
		t.Errorf("at %v, want %v (the empty reading teaches nothing)", s.At, want)
	}
	if _, changed := Merge(s, []byte(`{"rate_limits":{}}`), now); changed {
		t.Error("an empty reading counted as a change")
	}
}

func TestClaudeReadsHookState(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "statusline.json")
	live, err := os.ReadFile(filepath.Join(fixtures, "claude/synthetic_statusline_live.jsonl"))
	if err != nil {
		t.Fatal(err)
	}
	s, _ := Merge(StatusLine{}, live, time.Date(2026, 10, 24, 9, 0, 0, 0, time.UTC))
	if err := WriteStatusLine(path, s); err != nil {
		t.Fatal(err)
	}
	r := New(Options{StatusLine: path})
	l, ok := find(r.Read(time.Date(2026, 10, 24, 10, 0, 0, 0, time.UTC)), model.Claude)
	if !ok || l.Source != model.LimitStatusLine || len(l.Windows) != 1 || l.Windows[0].UsedPercent != 30 {
		t.Fatalf("got %+v %v", l, ok)
	}
	if got := r.Read(time.Now(), model.Claude); len(got) != 0 {
		t.Fatalf("disabled provider read: %+v", got)
	}
}

// claudeConfigFile writes a .claude.json with the given cachedUsageUtilization among other keys.
func claudeConfigFile(t *testing.T, path, cached string) {
	t.Helper()
	body := `{"numStartups":3,"oauthAccount":{"emailAddress":"someone@example.com"},"cachedUsageUtilization":` + cached + `}`
	if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
		t.Fatal(err)
	}
}

func TestClaudeReadsItsOwnSavedLimits(t *testing.T) {
	path := filepath.Join(t.TempDir(), ".claude.json")
	at := time.Date(2026, 12, 28, 6, 0, 0, 0, time.UTC)
	claudeConfigFile(t, path, fmt.Sprintf(`{"fetchedAtMs":%d,"accountUuid":"x","utilization":{
		"five_hour":{"utilization":3,"resets_at":"2026-12-28T10:50:00.123456+00:00"},
		"seven_day":{"utilization":94,"resets_at":"2026-12-29T09:00:00+00:00","used_dollars":null},
		"seven_day_opus":null,"extra_usage":{"utilization":50},"limits":[{"kind":"session","percent":3}]}}`, at.UnixMilli()))
	r := New(Options{ClaudeConfig: path})
	now := at.Add(8 * time.Minute)
	l, ok := find(r.Read(now), model.Claude)
	if !ok || l.Source != model.LimitCache || !l.ObservedAt.Equal(at) || len(l.Windows) != 2 {
		t.Fatalf("got %+v %v", l, ok)
	}
	s, w := l.Windows[0], l.Windows[1]
	if s.ID != "session" || s.UsedPercent != 3 || w.ID != "weekly" || w.UsedPercent != 94 || w.Confidence != model.Measured ||
		!w.ResetsAt.Equal(time.Date(2026, 12, 29, 9, 0, 0, 0, time.UTC)) {
		t.Fatalf("windows %+v %+v", s, w)
	}

	// Half a file is what a reader sees while Claude Code writes; the last reading holds.
	if err := os.WriteFile(path, []byte(`{"numStartups":3,"cachedUsageUtil`), 0o600); err != nil {
		t.Fatal(err)
	}
	if l, ok := find(r.Read(now), model.Claude); !ok || len(l.Windows) != 2 {
		t.Fatalf("half a file dropped the reading: %+v", l)
	}
	claudeConfigFile(t, path, "null")
	if l, ok := find(r.Read(now), model.Claude); ok {
		t.Fatalf("a signed-out file still reads: %+v", l)
	}
}

func TestClaudeWindowWithoutResetExpires(t *testing.T) {
	path := filepath.Join(t.TempDir(), ".claude.json")
	at := time.Date(2026, 12, 28, 6, 0, 0, 0, time.UTC)
	claudeConfigFile(t, path, fmt.Sprintf(`{"fetchedAtMs":%d,"utilization":{
		"five_hour":{"utilization":0,"resets_at":null},"seven_day":{"utilization":12,"resets_at":null}}}`, at.UnixMilli()))
	r := New(Options{ClaudeConfig: path})
	if l, _ := find(r.Read(at.Add(time.Hour)), model.Claude); len(l.Windows) != 2 {
		t.Fatalf("got %+v", l)
	}
	if l, _ := find(r.Read(at.Add(6*time.Hour)), model.Claude); len(l.Windows) != 1 || l.Windows[0].ID != "weekly" {
		t.Fatalf("got %+v", l)
	}
}

func TestClaudeNewerReadingWins(t *testing.T) {
	dir := t.TempDir()
	hook, own := filepath.Join(dir, "statusline.json"), filepath.Join(dir, ".claude.json")
	at := time.Date(2026, 12, 28, 6, 0, 0, 0, time.UTC)
	reset := at.Add(4 * time.Hour).Unix()
	err := WriteStatusLine(hook, StatusLine{At: at, RateLimits: map[string]StatusWindow{
		"five_hour": {UsedPercentage: 40, ResetsAt: reset}, "seven_day_opus": {UsedPercentage: 9, ResetsAt: reset}}})
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		fetched time.Time
		source  string
		used    float64
	}{
		{at.Add(-time.Hour), model.LimitStatusLine, 40},
		{at.Add(time.Hour), model.LimitCache, 55},
	} {
		claudeConfigFile(t, own, fmt.Sprintf(`{"fetchedAtMs":%d,"utilization":{
			"five_hour":{"utilization":55,"resets_at":"2026-12-28T10:00:00Z"},
			"seven_day":{"utilization":70,"resets_at":"2026-12-30T10:00:00Z"}}}`, c.fetched.UnixMilli()))
		l, _ := find(New(Options{StatusLine: hook, ClaudeConfig: own}).Read(at.Add(2*time.Hour)), model.Claude)
		if l.Source != c.source || len(l.Windows) != 3 || l.Windows[0].UsedPercent != c.used ||
			l.Windows[1].ID != "weekly" || l.Windows[2].ID != "weekly_opus" {
			t.Errorf("fetched %v: got %+v", c.fetched, l)
		}
	}
}

func TestClaudeConfigLocation(t *testing.T) {
	for _, c := range []struct{ named, dir, want string }{
		{"", "", filepath.Join("home", ".claude.json")},
		{"", "work, other", filepath.Join("work", ".claude.json")},
		{"picked.json", "work", "picked.json"},
	} {
		t.Setenv("BURNRATE_CLAUDE_CONFIG", c.named)
		t.Setenv("CLAUDE_CONFIG_DIR", c.dir)
		if got := claudeConfig("home"); got != c.want {
			t.Errorf("%+v: got %s", c, got)
		}
	}
}

func TestDamagedDatesAndLengthsAreNoLimits(t *testing.T) {
	if unix(math.MaxInt64) != nil || unix(latest+1) != nil || unix(latest) == nil {
		t.Fatal("a reset past the year 9999 cannot be written as JSON")
	}
	line := `{"timestamp":"2026-12-01T00:00:00Z","payload":{"type":"token_count","rate_limits":{` +
		`"primary":{"used_percent":5,"window_minutes":9223372036854775807,"resets_at":1},` +
		`"secondary":{"used_percent":1e300,"window_minutes":300,"resets_at":9223372036854775807}}}}`
	l, ok := lastCodexReading([]byte(line))
	if !ok || len(l.Windows) != 1 || l.Windows[0].UsedPercent != 100 || l.Windows[0].ResetsAt != nil {
		t.Fatalf("%+v", l)
	}
	path := filepath.Join(t.TempDir(), "c.json")
	_ = os.WriteFile(path, []byte(`{"cachedUsageUtilization":{"fetchedAtMs":9223372036854775807,"utilization":{"five_hour":{"utilization":5}}}}`), 0o600)
	if s, _ := readClaudeConfig(path); len(s.RateLimits) != 0 {
		t.Fatalf("%+v", s)
	}
}

// Whatever a tool's log or Claude Code's file holds, the snapshot must still be JSON.
func FuzzReadings(f *testing.F) {
	f.Add([]byte(`{"timestamp":"2026-12-01T00:00:00Z","payload":{"rate_limits":{"primary":{"used_percent":5,"window_minutes":300,"resets_at":1}}}}`))
	f.Add([]byte(`{"cachedUsageUtilization":{"fetchedAtMs":1,"utilization":{"five_hour":{"utilization":5,"resets_at":"2026-12-01T00:00:00Z"}}}}`))
	path := filepath.Join(f.TempDir(), "c.json")
	f.Fuzz(func(t *testing.T, data []byte) {
		if l, ok := lastCodexReading(data); ok {
			if _, err := json.Marshal(l); err != nil {
				t.Fatal(err)
			}
		}
		if err := os.WriteFile(path, data, 0o600); err != nil {
			t.Fatal(err)
		}
		if s, ok := readClaudeConfig(path); ok {
			if _, err := json.Marshal(s); err != nil {
				t.Fatal(err)
			}
		}
	})
}
