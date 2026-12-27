package report

import (
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

func TestBuildFiltersDisabledProviderHistory(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	l := ledger.New(time.UTC)
	l.Apply("claude", "/c.jsonl", sources.Result{
		Project: "Alpha",
		Records: []sources.Record{{Key: 1, At: now, Session: "s1", Model: "claude-opus-5-5", Usage: pricing.Usage{Input: 100}}},
		Events:  []sources.Event{{At: now, Session: "s1"}},
	})
	l.Apply("codex", "/x.jsonl", sources.Result{
		Project: "Beta",
		Records: []sources.Record{{Key: 2, At: now, Session: "s2", Model: "codex-unknown-x", Usage: pricing.Usage{Input: 500}}},
		Events:  []sources.Event{{At: now, Session: "s2"}},
	})
	l.Sources["codex"] = ledger.SourceState{State: model.SourceDisabled}
	cat := pricing.Embedded()

	s := Build(l, cat, now, "codex")
	today := s.Periods["today"]
	if today.Tokens.Total != 100 || len(today.ByProvider) != 1 || today.ByProvider[0].ID != "claude" {
		t.Fatalf("disabled codex leaked into period: %+v", today)
	}
	if len(s.Daily) != 1 || s.Daily[0].Providers["codex"].Tokens != 0 {
		t.Fatalf("disabled codex leaked into daily: %+v", s.Daily)
	}
	if len(s.Coverage.UnpricedModels) != 0 {
		t.Fatalf("disabled unpriced model leaked: %v", s.Coverage.UnpricedModels)
	}
	if s.Coverage.Sources["codex"] != model.SourceDisabled {
		t.Fatalf("coverage source state lost: %v", s.Coverage.Sources)
	}
}

func TestForecast(t *testing.T) {
	ist := time.FixedZone("TRT", 3*3600)
	// 8 December, 00:00 local: 7 of 31 days gone.
	if f := Forecast(700, time.Date(2026, 12, 8, 0, 0, 0, 0, ist)); f == nil || *f != 3100 {
		t.Errorf("Forecast = %v, want 3100", f)
	}
	// February 2027 has 28 days; the 15th at 00:00 is halfway.
	if f := Forecast(100, time.Date(2027, 2, 15, 0, 0, 0, 0, time.UTC)); f == nil || *f != 200 {
		t.Errorf("Forecast = %v, want 200", f)
	}
	for _, c := range []struct {
		cost float64
		now  time.Time
	}{
		{500, time.Date(2026, 12, 2, 23, 0, 0, 0, ist)}, // under two days
		{0, time.Date(2026, 12, 20, 0, 0, 0, 0, ist)},   // nothing priced
	} {
		if f := Forecast(c.cost, c.now); f != nil {
			t.Errorf("Forecast(%v, %v) = %v, want nil", c.cost, c.now, *f)
		}
	}
}

func TestDailyMergesOverlappingTools(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	l := ledger.New(time.UTC)
	for _, tool := range []string{"claude", "codex"} {
		l.Apply(tool, "/"+tool, sources.Result{Events: []sources.Event{
			{At: now.Add(-4 * time.Minute), Session: tool}, {At: now, Session: tool},
		}})
	}
	s := Build(l, pricing.Embedded(), now)
	day := s.Daily[0]
	if day.ActiveS == 0 || day.ActiveS != day.Providers["claude"].ActiveS || day.ActiveS != s.Periods["today"].ActiveS {
		t.Fatalf("two tools at work together count once: day %d, claude %d, today %d",
			day.ActiveS, day.Providers["claude"].ActiveS, s.Periods["today"].ActiveS)
	}
}
