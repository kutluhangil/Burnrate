package ledger

import (
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

func TestSlotStart(t *testing.T) {
	for in, want := range map[string]string{
		"2026-12-02T10:00:00Z": "2026-12-02T10:00:00Z",
		"2026-12-02T10:14:59Z": "2026-12-02T10:00:00Z",
		"2026-12-02T10:15:00Z": "2026-12-02T10:15:00Z",
	} {
		if got := time.Unix(SlotStart(at(in)), 0).UTC(); !got.Equal(at(want)) {
			t.Errorf("SlotStart(%s) = %s, want %s", in, got, want)
		}
	}
}

func TestApplyKeepsRecentUsageInSlotsAndSessions(t *testing.T) {
	now := at("2026-12-10T12:00:00Z")
	l := New(utc)
	l.SetClock(func() time.Time { return now })
	agent := rec(2, "2026-12-10T11:20:00Z", "m", 30)
	agent.Agent = true
	l.Apply("claude", "a", sources.Result{
		Project: "Demo",
		Records: []sources.Record{rec(1, "2026-12-10T11:05:00Z", "m", 10), agent, rec(3, "2026-10-01T10:00:00Z", "m", 99)},
		Events:  []sources.Event{ev("2026-12-10T11:00:00Z"), ev("2026-12-10T11:40:00Z")},
	})
	if len(l.Series) != 2 {
		t.Fatalf("slots = %d, want 2 (the October record is too old)", len(l.Series))
	}
	su := l.Series[SlotStart(at("2026-12-10T11:15:00Z"))].Providers["claude"]
	if su.AgentTokens != 30 || su.Models[ModelKey("m", 0)].Input != 30 {
		t.Fatalf("slot %+v", su)
	}
	s := l.Sessions[sessionKey("claude", "s")]
	if s == nil || s.Project != "Demo" || !s.First.Equal(at("2026-12-10T11:00:00Z")) || !s.Last.Equal(at("2026-12-10T11:40:00Z")) {
		t.Fatalf("session %+v", s)
	}
	if s.Models[ModelKey("m", 0)].Input != 40 {
		t.Fatalf("session tokens %+v", s.Models)
	}
	now = now.Add(36 * 24 * time.Hour)
	l.Prune(now)
	if len(l.Series) != 0 || len(l.Sessions) != 0 {
		t.Fatalf("not pruned: %d slots, %d sessions", len(l.Series), len(l.Sessions))
	}
}

func TestSeriesSurvivesSaveAndLoad(t *testing.T) {
	now := at("2026-12-10T12:00:00Z")
	l := New(utc)
	l.SetClock(func() time.Time { return now })
	l.Apply("codex", "a", sources.Result{Records: []sources.Record{rec(1, "2026-12-10T11:05:00Z", "m", 10)}})
	path := filepath.Join(t.TempDir(), "ledger.gob")
	if err := l.Save(path); err != nil {
		t.Fatal(err)
	}
	back, rebuilt, err := Load(path, utc)
	if err != nil || rebuilt || !back.SeriesFilled || len(back.Series) != 1 || len(back.Sessions) != 1 {
		t.Fatalf("loaded %+v rebuilt=%v err=%v", back, rebuilt, err)
	}
}

func TestFillSeriesCatchesUpOnce(t *testing.T) {
	now := at("2026-12-10T12:00:00Z")
	l := New(utc)
	l.SetClock(func() time.Time { return now })
	l.SeriesFilled = false // a ledger from before 0.6
	res := sources.Result{Records: []sources.Record{rec(1, "2026-12-10T11:05:00Z", "m", 10)},
		Events: []sources.Event{ev("2026-12-10T11:05:00Z")},
		Cursor: sources.Cursor{LastEvent: at("2026-12-10T11:05:00Z")}}
	l.Apply("claude", "a", res)
	if len(l.Series) != 0 {
		t.Fatal("series filled before the catch-up")
	}
	seen := map[uint64]struct{}{}
	l.FillSeries("claude", "a", res, seen, now)
	l.FillSeries("claude", "a", res, seen, now) // a second copy of the same records adds nothing
	if su := l.Series[SlotStart(at("2026-12-10T11:00:00Z"))].Providers["claude"]; su.Models[ModelKey("m", 0)].Input != 10 {
		t.Fatalf("slot %+v", su.Models)
	}
	if len(l.Sessions) != 1 {
		t.Fatalf("sessions %d", len(l.Sessions))
	}
}
