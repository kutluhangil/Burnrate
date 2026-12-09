package forecast

import (
	"math"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
)

var now = time.Date(2026, 12, 10, 12, 0, 0, 0, time.UTC) // a Thursday

// burn spends usd in every slot of [from, to).
func burn(from, to time.Time, usd float64) []Point {
	var out []Point
	for t := from; t.Before(to); t = t.Add(ledger.SlotLength) {
		out = append(out, Point{Start: t.Unix(), USD: usd, Tokens: int64(usd * 1000)})
	}
	return out
}

func session(used float64, resets *time.Time) model.LimitWindow {
	return model.LimitWindow{ID: "session", Minutes: 300, UsedPercent: used, ResetsAt: resets, Confidence: model.Measured}
}

func in(d time.Duration) *time.Time { t := now.Add(d); return &t }

func steady() *Series { return NewSeries(burn(now.Add(-2*time.Hour), now, 1)...) } // $4 an hour

func TestPaceRefusesNoise(t *testing.T) {
	stale := session(40, in(time.Hour))
	stale.Confidence = model.Stale
	cases := map[string]struct {
		s        *Series
		w        model.LimitWindow
		observed time.Time
	}{
		"reading too small":   {steady(), session(3, in(time.Hour)), now},
		"nothing counted":     {NewSeries(), session(40, in(time.Hour)), now},
		"reset already past":  {steady(), session(40, in(-time.Minute)), now},
		"reading too old":     {steady(), session(40, in(time.Hour)), now.Add(-31 * time.Minute)},
		"window marked stale": {steady(), stale, now},
		"no window length":    {steady(), model.LimitWindow{ID: "model:x", UsedPercent: 100, Confidence: model.Measured}, now},
	}
	for name, c := range cases {
		if p := Pace(c.s, c.w, c.observed, now); p != nil {
			t.Errorf("%s: got %+v, want none", name, p)
		}
	}
}

func TestSteadyBurnAgainstAFixedResetProjectsPastTheCeiling(t *testing.T) {
	// $8 spent is 40%, so the ceiling is $20; $4 an hour for four more hours ends at $24.
	p := Pace(steady(), session(40, in(4*time.Hour)), now, now)
	if p == nil || p.Risk != Over || math.Abs(p.ProjectedPercent-120) > 1 {
		t.Fatalf("pace %+v, want about 120%% over", p)
	}
	if p.ExhaustsAt == nil || p.ExhaustsAt.Sub(now) < 175*time.Minute || p.ExhaustsAt.Sub(now) > 185*time.Minute {
		t.Fatalf("exhausts at %v, want about three hours from now", p.ExhaustsAt)
	}
}

func TestAWindowAtItsCeilingReportsOver(t *testing.T) {
	p := Pace(steady(), session(100, in(time.Hour)), now, now)
	if p == nil || p.Risk != Over || p.ExhaustsAt == nil || p.ExhaustsAt.Sub(now) > 2*time.Minute {
		t.Fatalf("pace %+v", p)
	}
}

func TestABurnThatStoppedStaysHealthy(t *testing.T) {
	s := NewSeries(burn(now.Add(-6*time.Hour), now.Add(-4*time.Hour), 1)...)
	p := Pace(s, session(40, in(2*time.Hour)), now, now)
	if p == nil || p.Risk != Healthy || p.ExhaustsAt != nil || math.Abs(p.ProjectedPercent-40) > 0.1 {
		t.Fatalf("pace %+v, want a flat 40%%", p)
	}
}

func TestARollingWindowReportsItsPeakAsOldUsageFallsOff(t *testing.T) {
	// No reset: the window rolls. Usage stopped four hours ago and falls off the far edge, so the
	// trajectory only goes down and its peak is where it stands now.
	s := NewSeries(burn(now.Add(-5*time.Hour), now.Add(-4*time.Hour), 1)...)
	p := Pace(s, session(40, nil), now, now)
	if p == nil || math.Abs(p.ProjectedPercent-40) > 0.1 || p.Risk != Healthy {
		t.Fatalf("pace %+v", p)
	}
}

func TestTheReadingAnchorsItsCeilingWhereItWasTaken(t *testing.T) {
	// 40% read twenty minutes ago against the $8 spent by then; the $1 spent since adds 5%.
	s := NewSeries(append(burn(now.Add(-2*time.Hour-15*time.Minute), now.Add(-15*time.Minute), 1),
		Point{Start: now.Add(-15 * time.Minute).Unix(), USD: 1, Tokens: 1000})...)
	observed := now.Add(-20 * time.Minute)
	w := session(40, in(10*time.Minute))
	p := Pace(s, w, observed, now)
	if p == nil || p.ProjectedPercent < 45 {
		t.Fatalf("pace %+v, want at least 45%%", p)
	}
}

// workweek spends $1 a slot from 09:00 to 17:00 on weekdays for the given number of days before now.
func workweek(days int) *Series {
	var pts []Point
	for d := days; d >= 0; d-- {
		day := now.AddDate(0, 0, -d).Truncate(24 * time.Hour)
		if wd := day.Weekday(); wd == time.Saturday || wd == time.Sunday {
			continue
		}
		end := day.Add(17 * time.Hour)
		if end.After(now) {
			end = now
		}
		pts = append(pts, burn(day.Add(9*time.Hour), end, 1)...)
	}
	return NewSeries(pts...)
}

func weekly(used float64, resets *time.Time) model.LimitWindow {
	return model.LimitWindow{ID: "weekly", Minutes: 10080, UsedPercent: used, ResetsAt: resets, Confidence: model.Measured}
}

func TestAWeeklyWindowFollowsTheHourOfWeekProfile(t *testing.T) {
	// Three days left: Thursday afternoon, Friday, a weekend. The last four hours burned $4 an
	// hour; flat, that is $288 more and well past the ceiling. The profile knows the weekend is
	// quiet and lands near two thirds.
	p := Pace(workweek(28), weekly(50, in(72*time.Hour)), now, now)
	if p == nil || p.ProjectedPercent < 55 || p.ProjectedPercent > 80 {
		t.Fatalf("pace %+v, want about 66%%", p)
	}
}

func TestAShortHistoryFallsBackToTheBurnRate(t *testing.T) {
	p := Pace(workweek(3), weekly(50, in(72*time.Hour)), now, now)
	if p == nil || p.Risk != Over {
		t.Fatalf("pace %+v, want the flat burn rate to run over", p)
	}
}

func TestTokensCarryTheForecastWhenNothingCouldBePriced(t *testing.T) {
	var pts []Point
	for _, p := range burn(now.Add(-2*time.Hour), now, 0) {
		p.Tokens, p.Unpriced = 1000, 1000
		pts = append(pts, p)
	}
	s := NewSeries(pts...)
	if b, ok := s.chooseBasis(now.Add(-5*time.Hour), now); !ok || b != byTokens {
		t.Fatalf("basis %v %v, want tokens", b, ok)
	}
	if p := Pace(s, session(40, in(4*time.Hour)), now, now); p == nil || p.Risk != Over {
		t.Fatalf("pace %+v", p)
	}
	if b, _ := steady().chooseBasis(now.Add(-5*time.Hour), now); b != byCost {
		t.Fatal("a fully priced window should count in dollars")
	}
}

func TestTheSmoothedRateWeightsRecentSlotsHardest(t *testing.T) {
	early := NewSeries(Point{Start: now.Add(-3 * time.Hour).Unix(), USD: 4})
	late := NewSeries(Point{Start: now.Add(-15 * time.Minute).Unix(), USD: 4})
	if e, l := early.ewma(byCost, now), late.ewma(byCost, now); !(l > e) || math.Abs(l-16) > 1e-9 {
		t.Fatalf("early %v late %v, want late = $16/h and more than early", e, l)
	}
}

func TestAPartialHourContributesItsFraction(t *testing.T) {
	var p profile
	p[slotOf(now)] = 10
	if got := p.expected(now, now.Add(30*time.Minute)); math.Abs(got-5) > 1e-9 {
		t.Fatalf("half an hour = %v, want 5", got)
	}
}

func TestRiskBands(t *testing.T) {
	for pct, want := range map[float64]string{0: Healthy, 89.9: Healthy, 90: AtRisk, 100: AtRisk, 100.1: Over} {
		if got := RiskOf(pct); got != want {
			t.Errorf("RiskOf(%v) = %s, want %s", pct, got, want)
		}
	}
}
