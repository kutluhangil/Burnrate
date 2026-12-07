package report

import (
	"testing"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/ledger"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/pricing"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources"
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
