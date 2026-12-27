package forecast

import (
	"math"
	"slices"
	"sort"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// No vendor publishes a numeric ceiling for a coding-tool subscription, so a plan-based window
// starts as an assumption in equivalent API dollars. Two things keep it from being a bare guess:
// a measured window of the same tool corrects the seed, and the user's own history raises it to
// whatever they have provably spent in one window. It never stops being derived.

// Ceiling is one plan window's seed, in equivalent API dollars.
type Ceiling struct {
	Minutes  int
	USD      float64
	Calendar bool // resets on the 1st of the month at 00:00 UTC rather than rolling
}

// Plan is one subscription tier of one tool.
type Plan struct {
	ID       string
	Label    string
	Ceilings []Ceiling
}

const (
	fiveHours = 300
	sevenDays = 10080
	month     = 43200
)

// Claude: Anthropic publishes only the relative scaling (Max 5x and 20x allow five and twenty
// times Pro), so only the Pro anchor is chosen. Copilot: the monthly AI credits of each plan at
// one credit = $0.01.
func claudePlan(id, label string, scale float64) Plan {
	return Plan{ID: id, Label: label, Ceilings: []Ceiling{{Minutes: fiveHours, USD: 5 * scale}, {Minutes: sevenDays, USD: 35 * scale}}}
}

func copilotPlan(id, label string, credits float64) Plan {
	return Plan{ID: id, Label: label, Ceilings: []Ceiling{{Minutes: month, USD: credits * 0.01, Calendar: true}}}
}

// Plans lists the tiers a user can pick, by provider.
var Plans = map[string][]Plan{
	model.Claude: {claudePlan("pro", "Pro", 1), claudePlan("max-5x", "Max 5x", 5), claudePlan("max-20x", "Max 20x", 20)},
	model.Copilot: {
		copilotPlan("pro", "Pro", 1500), copilotPlan("pro-plus", "Pro+", 7000), copilotPlan("max", "Max", 20000),
		copilotPlan("business", "Business", 1900), copilotPlan("enterprise", "Enterprise", 3900),
	},
}

// ParsePlans reads "claude=max-5x,copilot=pro" into provider → plan id.
func ParsePlans(s string) map[string]string {
	out := map[string]string{}
	for p := range strings.SplitSeq(s, ",") {
		if provider, id, ok := strings.Cut(p, "="); ok {
			provider, id = strings.TrimSpace(provider), strings.TrimSpace(id)
			if provider != "" && id != "" {
				out[provider] = id
			}
		}
	}
	return out
}

// FindPlan looks a tier up by provider and id.
func FindPlan(provider, id string) (Plan, bool) {
	i := slices.IndexFunc(Plans[provider], func(p Plan) bool { return p.ID == id })
	if i < 0 {
		return Plan{}, false
	}
	return Plans[provider][i], true
}

const (
	minCalibration   = 15.0 // below, rounding in the reading swamps the implied ceiling
	maxCalibration   = 99.0 // at and above, the tool is clamping and real use may be past it
	minCorrection    = 0.1
	maxCorrection    = 10.0
	observationHours = 192 // eight days of sessions
	longObservation  = 840 // 35 days, all the ledger keeps by the hour: a week needs weeks to compare with
	minObserved      = 8   // fewer windows and the 90th percentile is picking one of three
)

// PlanLimit estimates the windows of plan that nothing measured, or nil when there are none or
// the spending is not fully priced (an unknown price stays unknown, it is not counted as zero).
func PlanLimit(s *Series, provider string, plan Plan, measured *model.Limit, now time.Time) *model.Limit {
	correction := calibrate(s, plan, measured)
	out := &model.Limit{ID: provider, Source: model.LimitPlan, Plan: plan.ID, ObservedAt: now, Windows: []model.LimitWindow{}}
	for _, c := range plan.Ceilings {
		w := limits.Window(c.Minutes, 0, nil)
		if measuredWindow(measured, w.ID) != nil {
			continue
		}
		span := time.Duration(c.Minutes) * time.Minute
		from := now.Add(-span)
		if c.Calendar {
			start := time.Date(now.UTC().Year(), now.UTC().Month(), 1, 0, 0, 0, 0, time.UTC)
			next := start.AddDate(0, 1, 0)
			from, w.ResetsAt, w.Label = start, &next, "Month" // as the Copilot limit read from logs
		}
		spent, complete := s.Cost(from, now)
		if !complete {
			continue
		}
		ceiling := c.USD * correction
		if !c.Calendar {
			if seen, ok := observedCeiling(s, c.Minutes, now); ok && seen > ceiling {
				ceiling = seen
			}
		}
		w.UsedPercent = round1(percentOf(ceiling, spent))
		w.Confidence = model.Derived
		w.Pace = Pace(s, w, now, now)
		out.Windows = append(out.Windows, w)
	}
	if len(out.Windows) == 0 {
		return nil
	}
	return out
}

func measuredWindow(l *model.Limit, id string) *model.LimitWindow {
	if l == nil {
		return nil
	}
	for i := range l.Windows {
		if l.Windows[i].ID == id && l.Windows[i].Confidence == model.Measured {
			return &l.Windows[i]
		}
	}
	return nil
}

// calibrate compares the ceiling a measured window implies with the plan's seed for that window
// and returns the factor to apply to the plan's other windows; 1 when nothing qualifies.
func calibrate(s *Series, plan Plan, measured *model.Limit) float64 {
	for _, c := range plan.Ceilings {
		w := measuredWindow(measured, limits.Window(c.Minutes, 0, nil).ID)
		if w == nil || w.UsedPercent < minCalibration || w.UsedPercent >= maxCalibration {
			continue
		}
		span := time.Duration(c.Minutes) * time.Minute
		spent, complete := s.Cost(measured.ObservedAt.Add(-span), measured.ObservedAt)
		if !complete || spent <= 0 {
			continue
		}
		factor := spent / (w.UsedPercent / 100) / c.USD
		if factor >= minCorrection && factor <= maxCorrection {
			return factor
		}
	}
	return 1
}

// observedCeiling is a floor the user's own history puts under the ceiling: nobody can spend more
// in a window than it holds. The 90th percentile of fully covered window sums rather than the
// maximum, so one mispriced hour cannot redefine the plan. Spending little proves nothing, so this
// only ever raises a seed.
func observedCeiling(s *Series, minutes int, now time.Time) (float64, bool) {
	reach := observationHours * time.Hour
	if minutes > 1440 {
		reach = longObservation * time.Hour
	}
	hours := map[int64]float64{}
	for _, p := range s.span(now.Add(-reach), now) {
		if p.Unpriced > 0 {
			return 0, false
		}
		hours[p.Start-p.Start%3600] += p.USD
	}
	starts := make([]int64, 0, len(hours))
	for h := range hours {
		starts = append(starts, h)
	}
	if len(starts) == 0 {
		return 0, false
	}
	sort.Slice(starts, func(i, j int) bool { return starts[i] < starts[j] })
	last := starts[len(starts)-1]
	span := int64(minutes) * 60
	var sums []float64
	far, total := 0, 0.0
	for _, anchor := range starts {
		end := anchor + span
		for far < len(starts) && starts[far] < end {
			total += hours[starts[far]]
			far++
		}
		if end <= last+3600 {
			sums = append(sums, total)
		}
		total -= hours[anchor]
	}
	if len(sums) < minObserved {
		return 0, false
	}
	sort.Float64s(sums)
	rank := int(math.Ceil(float64(len(sums))*0.9)) - 1
	floor := sums[min(max(rank, 0), len(sums)-1)]
	return floor, floor > 0
}
