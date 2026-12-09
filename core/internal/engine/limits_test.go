package engine

import (
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/quota"
)

func TestSnapshotCarriesMeasuredLimits(t *testing.T) {
	dir := t.TempDir()
	state := filepath.Join(dir, "statusline.json")
	now := time.Date(2026, 7, 25, 22, 0, 0, 0, time.UTC)
	s, _ := limits.Merge(limits.StatusLine{}, []byte(`{"rate_limits":{"five_hour":{"used_percentage":44,"resets_at":1785007800}}}`), now)
	if err := limits.WriteStatusLine(state, s); err != nil {
		t.Fatal(err)
	}
	open := func(disabled ...string) model.Snapshot {
		e, errs := Open(Options{
			LedgerPath: filepath.Join(dir, "ledger.gob"),
			CacheDir:   filepath.Join(dir, "cache"),
			Disabled:   disabled,
			Now:        func() time.Time { return now },
			Limits:     limits.New(limits.Options{StatusLine: state}),
		})
		if len(errs) > 0 {
			t.Fatal(errs)
		}
		return e.Snapshot()
	}
	if got := open().Limits; len(got) != 1 || got[0].ID != model.Claude || got[0].Windows[0].UsedPercent != 44 {
		t.Fatalf("limits %+v", got)
	}
	if got := open(model.Claude).Limits; len(got) != 0 {
		t.Fatalf("disabled provider in limits: %+v", got)
	}
	_ = os.Remove(state)
	if got := open().Limits; got == nil || len(got) != 0 {
		t.Fatalf("want an empty list, got %#v", got)
	}
}

func TestSnapshotPricesTheLastQuotaWindows(t *testing.T) {
	dir := t.TempDir()
	now := time.Date(2026, 7, 25, 22, 0, 0, 0, time.UTC)
	e, errs := Open(Options{
		LedgerPath: filepath.Join(dir, "ledger.gob"),
		CacheDir:   filepath.Join(dir, "cache"),
		Now:        func() time.Time { return now },
	})
	if len(errs) > 0 {
		t.Fatal(errs)
	}
	if got := e.Snapshot().QuotaSpend; got != nil {
		t.Fatalf("spend before any quota: %+v", got)
	}
	reset := now.Add(3 * 24 * time.Hour)
	e.rememberQuota(quota.Report{Providers: []quota.Provider{{ID: model.Claude, State: quota.StateOK, Windows: []quota.Window{
		{ID: "weekly", ResetsAt: &reset}, {ID: "monthly", ResetsAt: &reset}, {ID: "session"},
	}}}})
	got := e.Snapshot().QuotaSpend
	if len(got) != 1 || got[0].Window != "weekly" || len(got[0].Spend) != 4 || !got[0].Spend[0].End.Equal(reset) {
		t.Fatalf("quota spend %+v", got)
	}
}
