package forecast

import (
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

func record(key uint64, at time.Time, sess, mdl string, in int64) sources.Record {
	return sources.Record{Key: key, At: at, Session: sess, Model: mdl, Usage: pricing.Usage{Input: in}, Prompt: in}
}

func testLedger() *ledger.Ledger {
	l := ledger.New(time.UTC)
	l.SetClock(func() time.Time { return now })
	return l
}

func TestRecentListsSessionsNewestFirstWithoutIDs(t *testing.T) {
	l := testLedger()
	l.Apply("claude", "a", sources.Result{Project: "Alpha", Records: []sources.Record{
		record(1, now.Add(-3*time.Hour), "s1", "claude-opus-5-5", 1000),
		record(2, now.Add(-2*time.Hour), "s1", "claude-opus-5-5", 3000),
	}})
	l.Apply("codex", "b", sources.Result{Project: "Beta", Records: []sources.Record{
		record(3, now.Add(-time.Hour), "s2", "not-a-real-model", 500),
	}})
	l.Apply("gemini", "c", sources.Result{Records: []sources.Record{record(4, now.Add(-time.Minute), "s3", "claude-opus-5-5", 1)}})
	rows := Recent(l, pricing.Embedded(), "gemini")
	if len(rows) != 2 || rows[0].Provider != "codex" || rows[1].Provider != "claude" {
		t.Fatalf("rows %+v", rows)
	}
	if rows[0].UnpricedTokens != 500 || rows[0].Cost != 0 || rows[0].Project != "Beta" {
		t.Fatalf("codex row %+v", rows[0])
	}
	c := rows[1]
	if c.Tokens != 4000 || c.Cost <= 0 || c.Model != "claude-opus-5-5" || !c.StartedAt.Equal(now.Add(-3*time.Hour)) || !c.LastAt.Equal(now.Add(-2*time.Hour)) {
		t.Fatalf("claude row %+v", c)
	}
}

func TestRecentIsCapped(t *testing.T) {
	l := testLedger()
	var recs []sources.Record
	for i := range MaxSessions + 5 {
		recs = append(recs, record(uint64(i+1), now.Add(-time.Duration(i)*time.Minute), string(rune('a'+i)), "claude-opus-5-5", 10))
	}
	l.Apply("claude", "a", sources.Result{Records: recs})
	if rows := Recent(l, pricing.Embedded()); len(rows) != MaxSessions || !rows[0].LastAt.Equal(now) {
		t.Fatalf("%d rows, first %+v", len(rows), rows[0])
	}
}

func TestApplyPacesMeasuredWindowsAndAddsPlanEstimates(t *testing.T) {
	l := testLedger()
	var recs []sources.Record
	for i := range 8 {
		recs = append(recs, record(uint64(i+1), now.Add(-time.Duration(i)*15*time.Minute-time.Minute), "s", "claude-opus-5-5", 100_000))
	}
	l.Apply("claude", "a", sources.Result{Records: recs})
	snap := model.EmptySnapshot(now)
	snap.Limits = []model.Limit{{ID: model.Claude, Source: model.LimitStatusLine, ObservedAt: now,
		Windows: []model.LimitWindow{session(40, in(4*time.Hour))}}}
	Apply(&snap, l, pricing.Embedded(), map[string]string{"claude": "max-5x", "copilot": "pro"}, now)
	if p := snap.Limits[0].Windows[0].Pace; p == nil || p.Risk != Over {
		t.Fatalf("measured window pace %+v", p)
	}
	if len(snap.Limits) != 3 {
		t.Fatalf("limits %+v, want the measured one and two plan estimates", snap.Limits)
	}
	if cp := snap.Limits[2]; cp.ID != model.Copilot || cp.Windows[0].UsedPercent != 0 {
		t.Fatalf("a picked plan with nothing spent should read 0%%: %+v", cp)
	}
	est := snap.Limits[1]
	if est.Source != model.LimitPlan || est.Plan != "max-5x" || len(est.Windows) != 1 || est.Windows[0].ID != "weekly" {
		t.Fatalf("estimate %+v", est)
	}
	if len(snap.Recent) != 1 {
		t.Fatalf("recent %+v", snap.Recent)
	}
}
