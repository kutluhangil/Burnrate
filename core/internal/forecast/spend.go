package forecast

import (
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// SpendWindows is how many windows Spend reports: the running one and three before it.
const SpendWindows = 4

// Spend prices the running window and the ones before it, newest first. The windows are laid
// end to end back from the window's reset, so a stale reading still lands on the right
// boundaries. Windows that began before the recent usage is kept are left out, as their totals
// would be short.
func Spend(s *Series, w model.LimitWindow, now time.Time) []model.WindowSpend {
	if w.Minutes <= 0 || w.ResetsAt == nil {
		return nil
	}
	length := time.Duration(w.Minutes) * time.Minute
	end := *w.ResetsAt
	if end.After(now) {
		end = end.Add(-length * time.Duration(end.Sub(now)/length))
	} else {
		end = end.Add(length * (time.Duration(now.Sub(end)/length) + 1))
	}
	oldest := now.Add(-ledger.Retention)
	var out []model.WindowSpend
	for i := 0; i < SpendWindows; i++ {
		start := end.Add(-length)
		if start.Before(oldest) {
			break
		}
		ws := model.WindowSpend{Start: start, End: end}
		for _, p := range s.span(start, end) {
			ws.Cost += p.USD
			ws.Tokens += p.Tokens
			ws.UnpricedTokens += p.Unpriced
		}
		out = append(out, ws)
		end = start
	}
	return out
}

// Anchor is a window known only from the network quota: its tool, id and reset.
type Anchor struct {
	Provider string
	Window   string
	ResetsAt time.Time
}

// AnchorMinutes is the length of a network quota window by its id; 0 when the id does not say.
func AnchorMinutes(id string) int {
	switch {
	case id == "session" || strings.HasSuffix(id, "-5h"):
		return 300
	case id == "weekly" || strings.HasPrefix(id, "weekly_") || strings.HasSuffix(id, "-weekly"):
		return 7 * 24 * 60
	}
	return 0
}

// AnchorSpend prices the network quota's windows the way Spend prices measured ones, skipping
// windows whose length is unknown and tools that are turned off.
func AnchorSpend(l *ledger.Ledger, cat *pricing.Catalog, anchors []Anchor, now time.Time, disabled ...string) []model.QuotaSpend {
	if len(anchors) == 0 {
		return nil
	}
	skip := map[string]bool{}
	for _, id := range disabled {
		skip[id] = true
	}
	series := BuildSeries(l, cat)
	var out []model.QuotaSpend
	for _, a := range anchors {
		minutes := AnchorMinutes(a.Window)
		if skip[a.Provider] || minutes == 0 {
			continue
		}
		reset := a.ResetsAt
		spend := Spend(series[a.Provider], model.LimitWindow{Minutes: minutes, ResetsAt: &reset}, now)
		if len(spend) > 0 {
			out = append(out, model.QuotaSpend{Provider: a.Provider, Window: a.Window, Spend: spend})
		}
	}
	return out
}
