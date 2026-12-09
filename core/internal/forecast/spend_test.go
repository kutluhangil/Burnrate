package forecast

import (
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

func TestSpendLaysWindowsBackFromTheReset(t *testing.T) {
	reset := now.Add(2 * time.Hour)
	s := NewSeries(
		Point{Start: now.Add(-time.Hour).Unix(), USD: 3, Tokens: 300},
		Point{Start: now.Add(-2 * time.Hour).Unix(), USD: 1, Tokens: 100, Unpriced: 40},
		Point{Start: now.Add(-6 * time.Hour).Unix(), USD: 5, Tokens: 500},
	)
	got := Spend(s, model.LimitWindow{Minutes: 300, ResetsAt: &reset}, now)
	if len(got) != SpendWindows {
		t.Fatalf("%d windows", len(got))
	}
	cur, prev := got[0], got[1]
	if !cur.End.Equal(reset) || !cur.Start.Equal(reset.Add(-5*time.Hour)) || cur.Cost != 4 || cur.Tokens != 400 || cur.UnpricedTokens != 40 {
		t.Fatalf("current %+v", cur)
	}
	if !prev.End.Equal(cur.Start) || prev.Cost != 5 || prev.Tokens != 500 {
		t.Fatalf("previous %+v", prev)
	}
}

func TestSpendFollowsAStaleResetIntoTheRunningWindow(t *testing.T) {
	old := now.Add(-26 * time.Hour) // a daily window that reset a day and two hours ago
	got := Spend(NewSeries(), model.LimitWindow{Minutes: 1440, ResetsAt: &old}, now)
	if len(got) == 0 || !got[0].End.Equal(old.Add(48*time.Hour)) || !got[0].Start.Before(now) {
		t.Fatalf("got %+v", got)
	}
}

func TestSpendStopsWhereTheSeriesEndsAndSkipsWindowsWithoutALength(t *testing.T) {
	reset := now.Add(24 * time.Hour)
	if got := Spend(NewSeries(), model.LimitWindow{Minutes: 43200, ResetsAt: &reset}, now); len(got) != 1 {
		t.Fatalf("monthly windows %d, want only the running one", len(got))
	}
	if got := Spend(NewSeries(), model.LimitWindow{ResetsAt: &reset}, now); got != nil {
		t.Fatalf("model window %+v", got)
	}
}

func TestAnchorMinutesByID(t *testing.T) {
	for id, want := range map[string]int{"session": 300, "gemini-5h": 300, "weekly": 10080, "weekly_opus": 10080,
		"3p-weekly": 10080, "monthly": 0, "model:x": 0} {
		if got := AnchorMinutes(id); got != want {
			t.Errorf("%s = %d, want %d", id, got, want)
		}
	}
}
