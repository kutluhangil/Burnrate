package model

import (
	"bytes"
	"encoding/json"
	"os"
	"testing"
	"time"
)

func TestFixtureDecodesStrictly(t *testing.T) {
	raw, err := os.ReadFile("../../testdata/snapshot-v1.json")
	if err != nil {
		t.Fatal(err)
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	var s Snapshot
	if err := dec.Decode(&s); err != nil {
		t.Fatalf("fixture does not match the schema: %v", err)
	}
	if s.V != Version || s.Type != "snapshot" {
		t.Fatalf("got type %q v%d", s.Type, s.V)
	}
	for _, id := range PeriodIDs {
		if _, ok := s.Periods[id]; !ok {
			t.Errorf("period %q missing", id)
		}
	}
	today := s.Periods["today"]
	tk := today.Tokens
	if tk.Total != tk.Input+tk.Output+tk.CacheRead+tk.CacheWrite {
		t.Errorf("today total %d does not equal the sum of its buckets", tk.Total)
	}
	if s.Periods["all"].Start != nil {
		t.Error(`"all" must have a null start`)
	}
	if got := today.ByProvider[0].TopModel; got == nil || *got != "claude-opus-5-5" {
		t.Errorf("top model = %v", got)
	}
	if len(s.Limits) != 5 || s.Limits[0].Source != LimitStatusLine || s.Limits[3].Windows[0].Confidence != Stale {
		t.Errorf("limits = %+v", s.Limits)
	}
	if p := s.Limits[0].Windows[1].Pace; p == nil || p.Risk != "over" || p.ExhaustsAt == nil {
		t.Errorf("weekly pace = %+v", p)
	}
	if sp := s.Limits[0].Windows[1].Spend; len(sp) != 3 || sp[0].Cost != 182.57 || !sp[1].End.Equal(sp[0].Start) {
		t.Errorf("weekly spend = %+v", sp)
	}
	if q := s.QuotaSpend; len(q) != 1 || q[0].Window != "weekly_opus" || q[0].Spend[0].Cost != 120.4 {
		t.Errorf("quota spend = %+v", q)
	}
	if est := s.Limits[4]; est.Source != LimitPlan || est.Windows[0].Confidence != Derived {
		t.Errorf("plan estimate = %+v", est)
	}
	if h := s.Hourly; h == nil || h.TypicalCost != 6.2 || len(h.Hours) != 4 || h.Hours[3].Tokens != 8200000 {
		t.Errorf("hourly = %+v", h)
	}
	if s.Burst == nil || s.Burst.Factor != 6.5 || len(s.Recent) != 2 || s.Recent[1].Model != "" {
		t.Errorf("burst %+v, recent %+v", s.Burst, s.Recent)
	}
}

func TestEmptySnapshotRoundTrips(t *testing.T) {
	s := EmptySnapshot(time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC))
	raw, err := json.Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	var back Snapshot
	if err := json.Unmarshal(raw, &back); err != nil {
		t.Fatal(err)
	}
	if len(back.Periods) != len(PeriodIDs)+1 { // plus Last30
		t.Fatalf("got %d periods", len(back.Periods))
	}
	if !bytes.Contains(raw, []byte(`"by_provider":[]`)) || !bytes.Contains(raw, []byte(`"daily":[]`)) ||
		!bytes.Contains(raw, []byte(`"limits":[]`)) || !bytes.Contains(raw, []byte(`"recent_sessions":[]`)) ||
		bytes.Contains(raw, []byte(`"burst"`)) {
		t.Fatalf("empty lists must encode as [] not null: %s", raw)
	}
}
