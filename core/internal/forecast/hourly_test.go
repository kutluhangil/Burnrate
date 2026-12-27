package forecast

import (
	"testing"
	"time"
)

func TestHourlyFoldsSlotsIntoLocalClockHours(t *testing.T) {
	// A half-hour offset: the clock hour starts at :30 UTC.
	loc := time.FixedZone("+05:30", 5*3600+1800)
	now := time.Date(2026, 12, 3, 10, 20, 5, 0, loc)
	at := func(h, m int) int64 { return time.Date(2026, 12, 3, h, m, 0, 0, loc).Unix() }
	old := now.AddDate(0, 0, -3).Unix() / 900 * 900
	got := Hourly(map[string]*Series{
		"claude": NewSeries(Point{Start: at(10, 0), USD: 1, Tokens: 100}, Point{Start: at(10, 15), USD: 2, Tokens: 200},
			Point{Start: at(8, 45), USD: 5, Tokens: 500}, Point{Start: old, USD: 9, Tokens: 900}),
		"codex": NewSeries(Point{Start: at(10, 0), Unpriced: 50, Tokens: 50}),
	}, now)
	if got == nil || len(got.Hours) != 2 {
		t.Fatalf("got %+v", got)
	}
	if h := got.Hours[1]; !h.Start.Equal(time.Date(2026, 12, 3, 10, 0, 0, 0, loc)) || h.Cost != 3 || h.Tokens != 350 || h.UnpricedTokens != 50 {
		t.Errorf("running hour = %+v", h)
	}
	// Hours hold 350, 500 and (three days ago) 900 tokens; the median covers all of them.
	if got.TypicalTokens != 500 || got.TypicalCost != 5 {
		t.Errorf("typical = %v, %v", got.TypicalCost, got.TypicalTokens)
	}
}

func TestHourlyIsNilWithoutUsage(t *testing.T) {
	if got := Hourly(map[string]*Series{"claude": NewSeries()}, time.Now()); got != nil {
		t.Errorf("got %+v", got)
	}
}
