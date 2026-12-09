package ledger

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

var utc = time.UTC

func at(s string) time.Time {
	t, err := time.Parse(time.RFC3339, s)
	if err != nil {
		panic(err)
	}
	return t
}

func rec(key uint64, when, model string, in int64) sources.Record {
	return sources.Record{Key: key, At: at(when), Session: "s", Model: model, Usage: pricing.Usage{Input: in}, Prompt: in}
}

func TestApplyDropsRepeatedKeys(t *testing.T) {
	l := New(utc)
	l.Apply("claude", "a.jsonl", sources.Result{Records: []sources.Record{
		rec(1, "2026-12-02T10:00:00Z", "m", 5),
		rec(1, "2026-12-02T10:00:01Z", "m", 5),
		rec(0, "2026-12-02T10:00:02Z", "m", 7),
		rec(0, "2026-12-02T10:00:03Z", "m", 7), // key 0 = never deduplicated
	}})
	l.Apply("claude", "b.jsonl", sources.Result{Records: []sources.Record{rec(1, "2026-12-02T11:00:00Z", "m", 5)}})
	tok := l.Days["2026-12-02"].Providers["claude"].Models[ModelKey("m", 0)]
	if tok.Input != 19 || tok.Requests != 3 {
		t.Fatalf("tokens = %+v", tok)
	}
}

func TestApplyFilesLongPromptsInABucket(t *testing.T) {
	l := New(utc)
	l.Apply("claude", "a", sources.Result{Records: []sources.Record{rec(0, "2026-12-02T10:00:00Z", "m", 150_000)}})
	if _, ok := l.Days["2026-12-02"].Providers["claude"].Models[ModelKey("m", 1)]; !ok {
		t.Fatal("150K prompt should be in bucket 1")
	}
}

func ev(when string) sources.Event { return sources.Event{At: at(when), Session: "s"} }

func TestActiveMinutesFollowGaps(t *testing.T) {
	l := New(utc)
	l.Apply("claude", "a", sources.Result{Events: []sources.Event{
		ev("2026-12-02T10:00:10Z"),
		ev("2026-12-02T10:04:50Z"), // 4m40s later: 10:00…10:04 active
		ev("2026-12-02T10:30:00Z"), // after a long pause: only 10:30
	}})
	pd := l.Days["2026-12-02"].Providers["claude"]
	if got := pd.Minutes.Count(); got != 6 {
		t.Fatalf("active minutes = %d, want 6", got)
	}
	if len(pd.Sessions) != 1 {
		t.Fatalf("sessions = %d", len(pd.Sessions))
	}
	// The next read continues from the stored last event.
	l.Apply("claude", "a", sources.Result{Cursor: l.Files["a"].Cursor, Events: []sources.Event{ev("2026-12-02T10:33:00Z")}})
	if got := l.Days["2026-12-02"].Providers["claude"].Minutes.Count(); got != 9 {
		t.Fatalf("after continuation = %d, want 9", got)
	}
}

func TestActiveTimeCrossesMidnightInLocalTime(t *testing.T) {
	ist := time.FixedZone("TRT", 3*3600)
	l := New(ist)
	l.Apply("codex", "a", sources.Result{Events: []sources.Event{ev("2026-12-02T20:58:00Z"), ev("2026-12-02T21:01:00Z")}})
	if l.Days["2026-12-02"].Providers["codex"].Minutes.Count() != 2 || l.Days["2026-12-03"].Providers["codex"].Minutes.Count() != 2 {
		t.Fatalf("23:58–00:01 local should split 2 + 2 minutes: %v", l.SortedDates())
	}
}

func TestSaveLoadRoundTrip(t *testing.T) {
	path := filepath.Join(t.TempDir(), "sub", "ledger.gob")
	l := New(utc)
	l.Apply("claude", "a", sources.Result{
		Records: []sources.Record{rec(9, "2026-12-02T10:00:00Z", "m", 3)},
		Events:  []sources.Event{ev("2026-12-02T10:00:00Z")},
		Cursor:  sources.Cursor{Offset: 42},
		Project: "Demo",
	})
	if err := l.Save(path); err != nil {
		t.Fatal(err)
	}
	back, rebuilt, err := Load(path, utc)
	if err != nil || rebuilt {
		t.Fatalf("load: %v rebuilt=%v", err, rebuilt)
	}
	if back.Files["a"].Cursor.Offset != 42 || back.Files["a"].Project != "Demo" {
		t.Fatalf("file = %+v", back.Files["a"])
	}
	if _, ok := back.Seen[9]; !ok {
		t.Fatal("seen keys lost")
	}
	if _, rebuilt, _ := Load(filepath.Join(t.TempDir(), "none"), utc); !rebuilt {
		t.Fatal("missing file should report a rebuild")
	}
}

func TestModelKeyRoundTrip(t *testing.T) {
	m, b := SplitModelKey(ModelKey("claude-opus-5-5", 2))
	if m != "claude-opus-5-5" || b != 2 {
		t.Fatalf("%q %d", m, b)
	}
	if m, b := SplitModelKey("weird#name"); m != "weird#name" || b != 0 {
		t.Fatalf("%q %d", m, b)
	}
}

func TestRenameModelsMerges(t *testing.T) {
	l := New(time.UTC)
	pd := &ProviderDay{Models: map[string]*Tokens{
		ModelKey("old-alias", 0): {Usage: pricing.Usage{Input: 10}, Requests: 1},
		ModelKey("real", 0):      {Usage: pricing.Usage{Input: 5}, Requests: 2},
		ModelKey("other", 1):     {Usage: pricing.Usage{Output: 7}, Requests: 1},
	}}
	l.Days["2026-12-03"] = &Day{Providers: map[string]*ProviderDay{"antigravity": pd}}
	rename := func(m string) string {
		if m == "old-alias" {
			return "real"
		}
		return m
	}
	if !l.RenameModels("antigravity", rename) {
		t.Fatal("expected a change")
	}
	got := pd.Models[ModelKey("real", 0)]
	if len(pd.Models) != 2 || got.Input != 15 || got.Requests != 3 {
		t.Fatalf("merge wrong: %+v (%d keys)", got, len(pd.Models))
	}
	if l.RenameModels("antigravity", rename) || l.RenameModels("claude", rename) {
		t.Fatal("second pass and other providers must not change")
	}
}

func TestProjectsFiledAndCaughtUp(t *testing.T) {
	at := time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC)
	rec := func(key uint64, in int64) sources.Record {
		return sources.Record{Key: key, At: at, Model: "m", Usage: pricing.Usage{Input: in}}
	}
	fresh := New(time.UTC)
	fresh.Apply("claude", "/a.jsonl", sources.Result{Project: "Alpha", Records: []sources.Record{rec(1, 10)}})
	if got := fresh.Days["2026-12-03"].Providers["claude"].Projects["Alpha"][ModelKey("m", 0)]; got == nil || got.Input != 10 {
		t.Fatalf("fresh ledger must file by project: %+v", got)
	}

	// A ledger from before projects: totals exist, projects do not. The file has since grown
	// by record 3, which the next scan will count; the catch-up must leave it alone.
	old := New(time.UTC)
	old.ProjectsFilled = false
	old.Apply("claude", "/a.jsonl", sources.Result{Project: "Alpha", Records: []sources.Record{rec(1, 10), rec(2, 5)}})
	pd := old.Days["2026-12-03"].Providers["claude"]
	if pd.Projects != nil {
		t.Fatal("no project filing before the catch-up")
	}
	full := sources.Result{Records: []sources.Record{rec(1, 10), rec(2, 5), rec(3, 99)}}
	seen := map[uint64]struct{}{}
	old.FillProjects("claude", "/a.jsonl", full, seen)
	old.FillProjects("claude", "/copy.jsonl", full, seen) // resumed session copying history
	if got := pd.Projects["Alpha"][ModelKey("m", 0)]; got == nil || got.Input != 15 || got.Requests != 2 {
		t.Fatalf("catch-up wrong: %+v", got)
	}
}

func TestReloadRepairsEmptyGobMaps(t *testing.T) {
	path := filepath.Join(t.TempDir(), "ledger.gob")
	at := time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC)
	l := New(time.UTC)
	l.Apply("claude", "/a.jsonl", sources.Result{
		Events: []sources.Event{{At: at, Session: "s1"}},
	})
	if err := l.Save(path); err != nil {
		t.Fatal(err)
	}
	loaded, _, err := Load(path, time.UTC)
	if err != nil {
		t.Fatal(err)
	}
	loaded.Apply("claude", "/a.jsonl", sources.Result{
		Project: "Demo",
		Records: []sources.Record{{Key: 42, At: at.Add(time.Minute), Session: "s1", Model: "m", Usage: pricing.Usage{Input: 7}}},
	})
	if got := loaded.Days["2026-12-03"].Providers["claude"].Models[ModelKey("m", 0)]; got == nil || got.Input != 7 {
		t.Fatalf("after reload apply failed: %+v", got)
	}
}

func TestApplyKeepsTheProjectASessionStartedIn(t *testing.T) {
	l := New(utc)
	l.Apply("claude", "a.jsonl", sources.Result{Project: "~", Records: []sources.Record{rec(1, "2026-12-02T10:00:00Z", "m", 5)}})
	l.Apply("claude", "a.jsonl", sources.Result{Project: "elsewhere", Records: []sources.Record{rec(2, "2026-12-02T10:05:00Z", "m", 5)}})
	if got := l.Files["a.jsonl"].Project; got != "~" {
		t.Fatalf("project = %q, want the first one", got)
	}
}
