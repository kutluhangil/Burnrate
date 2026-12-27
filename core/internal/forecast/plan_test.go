package forecast

import (
	"math"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// hourly spends usd in the first slot of every hour of the last n hours.
func hourly(n int, usd float64) []Point {
	var out []Point
	for h := n; h >= 1; h-- {
		out = append(out, Point{Start: now.Add(-time.Duration(h) * time.Hour).Unix(), USD: usd, Tokens: 1000})
	}
	return out
}

func pro(t *testing.T, provider string) Plan {
	t.Helper()
	p, ok := FindPlan(provider, "pro")
	if !ok {
		t.Fatal("no pro plan")
	}
	return p
}

func TestAWindowTheUserReallySpentBecomesTheFloor(t *testing.T) {
	got, ok := observedCeiling(NewSeries(hourly(192, 2)...), 300, now)
	if !ok || math.Abs(got-10) > 1e-9 {
		t.Fatalf("floor %v %v, want $10 (five hours of $2)", got, ok)
	}
}

func TestAWeeklyCeilingComparesWithEarlierWeeks(t *testing.T) {
	// $1 an hour for 35 days: eight days alone hold too few whole weeks, and the $35 seed of Pro
	// would read 480%.
	w := PlanLimit(NewSeries(hourly(840, 1)...), model.Claude, pro(t, model.Claude), nil, now).Windows[1]
	if w.ID != "weekly" || math.Abs(w.UsedPercent-100) > 0.1 {
		t.Fatalf("weekly %+v, want $168 of a $168 floor", w)
	}
}

func TestOneFreakHourDoesNotBecomeTheCeiling(t *testing.T) {
	pts := hourly(192, 2)
	pts[100].USD = 100
	if got, ok := observedCeiling(NewSeries(pts...), 300, now); !ok || got > 20 {
		t.Fatalf("floor %v, want it to ignore the $100 hour", got)
	}
}

func TestAnObservationNeedsCompletePricesAndEnoughHistory(t *testing.T) {
	pts := hourly(192, 2)
	pts[5].Unpriced = 10
	if _, ok := observedCeiling(NewSeries(pts...), 300, now); ok {
		t.Error("an unpriced hour should make the observation unusable")
	}
	if _, ok := observedCeiling(NewSeries(hourly(6, 2)...), 300, now); ok {
		t.Error("six hours cannot hold eight complete five-hour windows")
	}
}

func TestThePlanSeedIsUsedWithoutHistoryAndPastTheCeilingIsShown(t *testing.T) {
	// $10 in five hours against Pro's $5 seed: 200%, not capped at 100.
	s := NewSeries(Point{Start: now.Add(-time.Hour).Unix(), USD: 10, Tokens: 1000})
	l := PlanLimit(s, model.Claude, pro(t, model.Claude), nil, now)
	if l == nil || l.Source != model.LimitPlan || l.Plan != "pro" || len(l.Windows) != 2 {
		t.Fatalf("limit %+v", l)
	}
	w := l.Windows[0]
	if w.ID != "session" || w.UsedPercent != 200 || w.Confidence != model.Derived || w.ResetsAt != nil {
		t.Fatalf("session window %+v", w)
	}
	if l.Windows[1].ID != "weekly" || math.Abs(l.Windows[1].UsedPercent-28.6) > 0.1 {
		t.Fatalf("weekly window %+v, want $10 of $35", l.Windows[1])
	}
}

func TestHistoryOnlyEverRaisesTheSeed(t *testing.T) {
	// Eight days of $2 an hour: five-hour windows of $10 prove Pro's $5 seed too low.
	s := NewSeries(hourly(192, 2)...)
	w := PlanLimit(s, model.Claude, pro(t, model.Claude), nil, now).Windows[0]
	if math.Abs(w.UsedPercent-100) > 0.1 {
		t.Fatalf("session %v%%, want $10 of a $10 floor", w.UsedPercent)
	}
	// A quiet week proves nothing: the seed stays and the small spend reads small.
	quiet := NewSeries(hourly(192, 0.1)...)
	if w := PlanLimit(quiet, model.Claude, pro(t, model.Claude), nil, now).Windows[0]; math.Abs(w.UsedPercent-10) > 0.1 {
		t.Fatalf("quiet session %v%%, want $0.50 of the $5 seed", w.UsedPercent)
	}
}

func TestAMeasuredWindowWinsAndCalibratesTheRest(t *testing.T) {
	// The status line says the session is at 40% with $8 spent: the real ceiling is $20, four
	// times Pro's seed, so the weekly estimate uses 4 × $35.
	s := NewSeries(burn(now.Add(-2*time.Hour), now, 1)...)
	measured := &model.Limit{ID: model.Claude, Source: model.LimitStatusLine, ObservedAt: now,
		Windows: []model.LimitWindow{session(40, in(3*time.Hour))}}
	l := PlanLimit(s, model.Claude, pro(t, model.Claude), measured, now)
	if l == nil || len(l.Windows) != 1 || l.Windows[0].ID != "weekly" {
		t.Fatalf("limit %+v, want only the weekly estimate", l)
	}
	if got := l.Windows[0].UsedPercent; math.Abs(got-100*8.0/140) > 0.1 {
		t.Fatalf("weekly %v%%, want $8 of $140", got)
	}
}

func TestReadingsOutsideTheCalibrationBandAreIgnored(t *testing.T) {
	s := NewSeries(burn(now.Add(-2*time.Hour), now, 1)...)
	for _, used := range []float64{10, 99.5} {
		measured := &model.Limit{ID: model.Claude, ObservedAt: now, Windows: []model.LimitWindow{session(used, nil)}}
		if f := calibrate(s, pro(t, model.Claude), measured); f != 1 {
			t.Errorf("reading %v%%: factor %v, want 1", used, f)
		}
	}
	// $8 at 40% implies $20 against a $5 seed: 4×. At 0.4% it would imply 400× and is dropped.
	far := &model.Limit{ID: model.Claude, ObservedAt: now, Windows: []model.LimitWindow{session(40, nil)}}
	if f := calibrate(NewSeries(burn(now.Add(-2*time.Hour), now, 100)...), pro(t, model.Claude), far); f != 1 {
		t.Errorf("implausible factor %v applied", f)
	}
}

func TestUnpricedSpendingLeavesTheWindowOut(t *testing.T) {
	s := NewSeries(Point{Start: now.Add(-time.Hour).Unix(), USD: 1, Tokens: 2000, Unpriced: 1000})
	if l := PlanLimit(s, model.Claude, pro(t, model.Claude), nil, now); l != nil {
		t.Fatalf("limit %+v, want none", l)
	}
}

func TestCopilotCountsTheCalendarMonth(t *testing.T) {
	// $3 spent this month, $50 last month; Pro allows 1500 credits = $15.
	s := NewSeries(
		Point{Start: time.Date(2026, 11, 28, 10, 0, 0, 0, time.UTC).Unix(), USD: 50, Tokens: 1},
		Point{Start: time.Date(2026, 12, 2, 10, 0, 0, 0, time.UTC).Unix(), USD: 3, Tokens: 1},
	)
	l := PlanLimit(s, model.Copilot, pro(t, model.Copilot), nil, now)
	if l == nil || len(l.Windows) != 1 {
		t.Fatalf("limit %+v", l)
	}
	w := l.Windows[0]
	if w.ID != "monthly" || w.UsedPercent != 20 || w.ResetsAt == nil || !w.ResetsAt.Equal(time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC)) {
		t.Fatalf("window %+v", w)
	}
}
