package forecast

import (
	"math"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
)

const (
	// MinPacePercent: below this a reading is mostly rounding (3% is anywhere in 2.5–3.5) and the
	// ceiling it implies moves by a sixth.
	MinPacePercent = 5.0
	// StaleAfter: a reading older than this cannot anchor a projection; extrapolating an old
	// percentage against spending counted since invents a ceiling that never existed.
	StaleAfter = 30 * time.Minute

	ewmaAlpha       = 0.3
	ewmaBins        = 16 // four hours of fifteen-minute slots
	projectionSteps = 48
	profileMinDays  = 14 // one week would fit the profile to the very week it projects
	profileSlots    = 24 * 7
	minScale        = 0.1
	maxScale        = 10.0
	shortHorizon    = 6 * time.Hour
)

// Risk bands for a projected percentage.
const (
	Healthy = "healthy"
	AtRisk  = "at_risk"
	Over    = "over"
)

// RiskOf bands a projected percentage: under 90 healthy, up to 100 at risk, beyond that over.
func RiskOf(percent float64) string {
	switch {
	case percent < 90:
		return Healthy
	case percent <= 100:
		return AtRisk
	default:
		return Over
	}
}

// Pace projects where one window is heading by the time it resets, or nil when the projection
// would be built from noise: no length, a reading too small or too old, a reset already past,
// or no counted usage to relate the percentage to.
//
// A short window (a few hours) follows the smoothed recent burn rate. A long one follows the
// user's own hour-of-week shape scaled by how heavily this window has run against it, so one busy
// evening does not read as 900% by Sunday.
func Pace(s *Series, w model.LimitWindow, observedAt, now time.Time) *model.Pace {
	used := w.UsedPercent
	if math.IsNaN(used) || used < MinPacePercent || w.Minutes <= 0 || w.Confidence == model.Stale {
		return nil
	}
	span := time.Duration(w.Minutes) * time.Minute
	anchor := observedAt
	if anchor.After(now) {
		anchor = now
	}
	if now.Sub(anchor) > StaleAfter {
		return nil
	}
	b, ok := s.chooseBasis(anchor.Add(-span), anchor)
	if !ok {
		return nil
	}
	ceiling := s.total(b, anchor.Add(-span), anchor) / (used / 100)
	if ceiling <= 0 || math.IsInf(ceiling, 0) {
		return nil
	}
	spent := s.total(b, now.Add(-span), now)
	current := percentOf(ceiling, spent)

	// A window with a reset empties at that instant; one without is rolling, and what was spent
	// one span ago falls off its far edge as time moves on.
	horizon, rolling := span, true
	if w.ResetsAt != nil {
		horizon, rolling = w.ResetsAt.Sub(now), false
		if horizon <= 0 {
			return nil
		}
	}
	step := horizon / projectionSteps
	if step <= 0 {
		return nil
	}
	expect := s.model(b, now, span, horizon, spent)
	running, peak := spent, current
	var exhausts *time.Time
	cursor := now
	for range projectionSteps {
		next := cursor.Add(step)
		running += expect(cursor, next)
		if rolling {
			running -= s.total(b, cursor.Add(-span), next.Add(-span))
		}
		pct := percentOf(ceiling, math.Max(running, 0))
		peak = math.Max(peak, pct)
		if exhausts == nil && pct >= 100 {
			at := next
			exhausts = &at
		}
		cursor = next
	}
	return &model.Pace{ProjectedPercent: round1(peak), Risk: RiskOf(peak), ExhaustsAt: exhausts}
}

// model picks how much usage the next stretch of time is expected to carry.
func (s *Series) model(b basis, now time.Time, span, horizon time.Duration, spent float64) func(from, to time.Time) float64 {
	perHour := s.ewma(b, now)
	flat := func(from, to time.Time) float64 { return perHour * to.Sub(from).Hours() }
	if horizon <= shortHorizon {
		return flat
	}
	prof, ok := s.profile(b, now)
	if !ok {
		return flat
	}
	typical := prof.expected(now.Add(-span), now)
	if typical <= 0 {
		return flat
	}
	scale := min(max(spent/typical, minScale), maxScale)
	return func(from, to time.Time) float64 { return prof.expected(from, to) * scale }
}

// ewma is recent usage per hour, exponentially weighted. It starts at the first slot with any
// usage: leading empty slots are a session that had not begun, trailing ones are real idleness
// and pull the rate down.
func (s *Series) ewma(b basis, now time.Time) float64 {
	from := now.Add(-ewmaBins * ledger.SlotLength) // each bin then holds exactly one slot start
	var smoothed float64
	started := false
	for i := range ewmaBins {
		start := from.Add(time.Duration(i) * ledger.SlotLength)
		v := s.total(b, start, start.Add(ledger.SlotLength))
		switch {
		case started:
			smoothed = ewmaAlpha*v + (1-ewmaAlpha)*smoothed
		case v > 0:
			smoothed, started = v, true
		}
	}
	return smoothed * float64(time.Hour/ledger.SlotLength)
}

// profile is the mean usage in each hour of the week (UTC: only the shape is used, and a fixed
// offset relabels the slots without changing it).
type profile [profileSlots]float64

func (s *Series) profile(b basis, now time.Time) (*profile, bool) {
	first, ok := s.first()
	if !ok {
		return nil, false
	}
	observed := now.Sub(time.Unix(first, 0))
	if observed < profileMinDays*24*time.Hour {
		return nil, false
	}
	weeks := observed.Hours() / (24 * 7)
	var p profile
	for _, pt := range s.points {
		p[slotOf(time.Unix(pt.Start, 0))] += pt.value(b)
	}
	for i := range p {
		p[i] /= weeks
	}
	return &p, true
}

// expected integrates the profile over [from, to), hour by hour, partial hours by fraction.
func (p *profile) expected(from, to time.Time) float64 {
	var total float64
	for cur := from; cur.Before(to); {
		next := cur.Truncate(time.Hour).Add(time.Hour)
		if next.After(to) {
			next = to
		}
		total += p[slotOf(cur)] * next.Sub(cur).Hours()
		cur = next
	}
	return total
}

func slotOf(t time.Time) int {
	t = t.UTC()
	return (int(t.Weekday())+6)%7*24 + t.Hour()
}

// percentOf is spent as a share of ceiling, never below zero and capped at 999 so a bad ceiling
// cannot render an absurd number. Not capped at 100: being past the plan is what the app exists
// to show.
func percentOf(ceiling, spent float64) float64 {
	if ceiling <= 0 {
		return 0
	}
	return min(max(spent/ceiling*100, 0), 999)
}

func round1(v float64) float64 { return math.Round(v*10) / 10 }
