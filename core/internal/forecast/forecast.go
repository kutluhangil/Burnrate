package forecast

import (
	"maps"
	"slices"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// Apply adds the forecasts to a snapshot whose Limits were already read: a pace on every measured
// window, a plan-based limit for each provider the user named a plan for, what each window and
// the ones before it spent, the burst, the last 24 hours and the recent sessions. plans maps provider ids to plan ids.
func Apply(snap *model.Snapshot, l *ledger.Ledger, cat *pricing.Catalog, plans map[string]string, now time.Time, disabled ...string) {
	skip := map[string]bool{}
	for _, id := range disabled {
		skip[id] = true
	}
	series := BuildSeries(l, cat)
	for id := range skip {
		delete(series, id)
	}
	measured := map[string]*model.Limit{}
	for i := range snap.Limits {
		lim := &snap.Limits[i]
		measured[lim.ID] = lim
		for j := range lim.Windows {
			lim.Windows[j].Pace = Pace(series[lim.ID], lim.Windows[j], lim.ObservedAt, now)
		}
	}
	for _, provider := range slices.Sorted(maps.Keys(plans)) {
		if skip[provider] {
			continue
		}
		plan, ok := FindPlan(provider, plans[provider])
		if !ok {
			continue
		}
		if lim := PlanLimit(series[provider], provider, plan, measured[provider], now); lim != nil {
			snap.Limits = append(snap.Limits, *lim)
		}
	}
	for i := range snap.Limits {
		lim := &snap.Limits[i]
		for j := range lim.Windows {
			lim.Windows[j].Spend = Spend(series[lim.ID], lim.Windows[j], now)
		}
	}
	snap.Burst = Burst(series, now)
	snap.Hourly = Hourly(series, now)
	snap.Recent = Recent(l, cat, disabled...)
}
