package engine

import (
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/model"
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
