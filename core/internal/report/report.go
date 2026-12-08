// Package report turns the ledger into snapshots: totals per period and provider, costs at
// current prices, active time and the daily series.
package report

import (
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// Starts returns the first day of each period for the local date of now. "all" maps to "".
// Weeks start on Monday.
func Starts(now time.Time) map[string]string {
	y, m, d := now.Date()
	today := time.Date(y, m, d, 0, 0, 0, 0, now.Location())
	back := (int(today.Weekday()) + 6) % 7
	return map[string]string{
		"today": today.Format(time.DateOnly),
		"week":  today.AddDate(0, 0, -back).Format(time.DateOnly),
		"month": time.Date(y, m, 1, 0, 0, 0, 0, now.Location()).Format(time.DateOnly),
		"year":  time.Date(y, 1, 1, 0, 0, 0, 0, now.Location()).Format(time.DateOnly),
		"all":   "",

		model.Last30: today.AddDate(0, 0, -29).Format(time.DateOnly),
	}
}

// ForecastAfter is how much of the month must have passed before Forecast gives a figure:
// earlier, one busy or quiet day would swing it wildly.
const ForecastAfter = 2 * 24 * time.Hour

// Forecast carries the month's cost so far at the same pace to the month's end. Nil before
// ForecastAfter or without a cost.
func Forecast(cost float64, now time.Time) *float64 {
	y, m, _ := now.Date()
	start := time.Date(y, m, 1, 0, 0, 0, 0, now.Location())
	end := start.AddDate(0, 1, 0)
	elapsed := now.Sub(start)
	if cost <= 0 || elapsed < ForecastAfter {
		return nil
	}
	f := cost * float64(end.Sub(start)) / float64(elapsed)
	return &f
}

// Build makes a full snapshot.
func Build(l *ledger.Ledger, cat *pricing.Catalog, now time.Time, disabled ...string) model.Snapshot {
	now = now.In(l.Location())
	s := model.EmptySnapshot(now)
	today := now.Format(time.DateOnly)
	for id, start := range Starts(now) {
		s.Periods[id] = Range(l, cat, start, today, disabled...)
	}
	if m, ok := s.Periods["month"]; ok {
		m.Forecast = Forecast(m.Cost, now)
		s.Periods["month"] = m
	}
	skip := disabledSet(disabled)
	s.Daily = daily(l, cat, skip)
	s.Coverage = coverage(l, cat, skip)
	return s
}

func disabledSet(disabled []string) map[string]bool {
	if len(disabled) == 0 {
		return nil
	}
	m := make(map[string]bool, len(disabled))
	for _, id := range disabled {
		m[id] = true
	}
	return m
}

// Range totals the days from start to end inclusive (YYYY-MM-DD; an empty start means all).
func Range(l *ledger.Ledger, cat *pricing.Catalog, start, end string, disabled ...string) model.Period {
	skip := disabledSet(disabled)
	type acc struct {
		model.ProviderTotal
		modelCost map[string]float64
		modelTok  map[string]int64
		sessions  map[string]struct{}
	}
	providers := map[string]*acc{}
	projects := map[string]*projectAcc{}
	allSessions := map[string]struct{}{}
	var activeAll int64

	for _, date := range l.SortedDates() {
		if (start != "" && date < start) || date > end {
			continue
		}
		var dayMinutes ledger.Minutes
		for id, pd := range l.Days[date].Providers {
			if skip[id] {
				continue
			}
			a := providers[id]
			if a == nil {
				a = &acc{ProviderTotal: model.ProviderTotal{ID: id}, modelCost: map[string]float64{},
					modelTok: map[string]int64{}, sessions: map[string]struct{}{}}
				providers[id] = a
			}
			for key, t := range pd.Models {
				name, bucket := ledger.SplitModelKey(key)
				addTokens(&a.Tokens, t.Usage)
				n := pricing.Normalize(name)
				a.modelTok[n] += total(t.Usage)
				if usd, ok := cat.Cost(name, bucket, t.Usage); ok {
					a.Cost += usd
					a.modelCost[n] += usd
				} else {
					a.UnpricedTokens += total(t.Usage)
				}
			}
			for name, models := range pd.Projects {
				pa := projects[name]
				if pa == nil {
					pa = &projectAcc{ProjectTotal: model.ProjectTotal{Name: name}, providers: map[string]bool{}}
					projects[name] = pa
				}
				pa.add(id, models, cat)
			}
			a.ActiveS += int64(pd.Minutes.Count()) * 60
			dayMinutes = dayMinutes.Or(pd.Minutes)
			for sid := range pd.Sessions {
				a.sessions[id+"\x00"+sid] = struct{}{}
				allSessions[id+"\x00"+sid] = struct{}{}
			}
		}
		activeAll += int64(dayMinutes.Count()) * 60
	}

	p := model.Period{ByProvider: []model.ProviderTotal{}, ByProject: topProjects(projects, 8),
		ActiveS: activeAll, Sessions: len(allSessions)}
	if start != "" {
		p.Start = &start
	}
	for _, a := range providers {
		a.Sessions = len(a.sessions)
		a.TopModel = top(a.modelCost, a.modelTok)
		p.Cost += a.Cost
		p.UnpricedTokens += a.UnpricedTokens
		sumTokens(&p.Tokens, a.Tokens)
		p.ByProvider = append(p.ByProvider, a.ProviderTotal)
	}
	for i := range p.ByProvider {
		pt := &p.ByProvider[i]
		switch {
		case p.Cost > 0:
			pt.Share = pt.Cost / p.Cost
		case p.Tokens.Total > 0:
			pt.Share = float64(pt.Tokens.Total) / float64(p.Tokens.Total)
		}
	}
	sort.Slice(p.ByProvider, func(i, j int) bool {
		a, b := p.ByProvider[i], p.ByProvider[j]
		if a.Cost != b.Cost {
			return a.Cost > b.Cost
		}
		if a.Tokens.Total != b.Tokens.Total {
			return a.Tokens.Total > b.Tokens.Total
		}
		return a.ID < b.ID
	})
	return p
}

type projectAcc struct {
	model.ProjectTotal
	providers map[string]bool
}

func (pa *projectAcc) add(provider string, models map[string]*ledger.Tokens, cat *pricing.Catalog) {
	pa.providers[provider] = true
	for key, t := range models {
		name, bucket := ledger.SplitModelKey(key)
		pa.Tokens += total(t.Usage)
		if usd, ok := cat.Cost(name, bucket, t.Usage); ok {
			pa.Cost += usd
		} else {
			pa.UnpricedTokens += total(t.Usage)
		}
	}
}

// topProjects returns the n projects with the highest cost, then the most tokens.
func topProjects(projects map[string]*projectAcc, n int) []model.ProjectTotal {
	out := make([]model.ProjectTotal, 0, len(projects))
	for _, pa := range projects {
		pt := pa.ProjectTotal
		pt.Providers = make([]string, 0, len(pa.providers))
		for id := range pa.providers {
			pt.Providers = append(pt.Providers, id)
		}
		sort.Strings(pt.Providers)
		out = append(out, pt)
	}
	sort.Slice(out, func(i, j int) bool {
		a, b := out[i], out[j]
		if a.Cost != b.Cost {
			return a.Cost > b.Cost
		}
		if a.Tokens != b.Tokens {
			return a.Tokens > b.Tokens
		}
		return a.Name < b.Name
	})
	if len(out) > n {
		out = out[:n]
	}
	return out
}

func daily(l *ledger.Ledger, cat *pricing.Catalog, skip map[string]bool) []model.Day {
	days := []model.Day{}
	for _, date := range l.SortedDates() {
		d := model.Day{Date: date, Providers: map[string]model.DayEntry{}}
		for id, pd := range l.Days[date].Providers {
			if skip[id] {
				continue
			}
			var e model.DayEntry
			for key, t := range pd.Models {
				name, bucket := ledger.SplitModelKey(key)
				e.Tokens += total(t.Usage)
				if usd, ok := cat.Cost(name, bucket, t.Usage); ok {
					e.Cost += usd
				}
			}
			e.ActiveS = int64(pd.Minutes.Count()) * 60
			d.Providers[id] = e
		}
		days = append(days, d)
	}
	return days
}

func coverage(l *ledger.Ledger, cat *pricing.Catalog, skip map[string]bool) model.Coverage {
	c := model.EmptySnapshot(time.Time{}).Coverage
	seen := map[string]bool{}
	for _, d := range l.Days {
		for id, pd := range d.Providers {
			if skip[id] {
				continue
			}
			for key := range pd.Models {
				name, _ := ledger.SplitModelKey(key)
				n := pricing.Normalize(name)
				if _, ok := cat.Lookup(name); !ok && !seen[n] {
					seen[n] = true
					c.UnpricedModels = append(c.UnpricedModels, n)
				}
			}
		}
	}
	sort.Strings(c.UnpricedModels)
	for id, st := range l.Sources {
		c.Sources[id] = st.State
		c.Files[id] = st.Files
		c.Skipped[id] = st.Skipped
	}
	return c
}

func total(u pricing.Usage) int64 {
	return u.Input + u.Output + u.CacheRead + u.CacheWrite5m + u.CacheWrite1h
}

func addTokens(t *model.Tokens, u pricing.Usage) {
	t.Input += u.Input
	t.Output += u.Output
	t.CacheRead += u.CacheRead
	t.CacheWrite += u.CacheWrite5m + u.CacheWrite1h
	t.Reasoning += u.Reasoning
	t.Total += total(u)
}

func sumTokens(t *model.Tokens, o model.Tokens) {
	t.Input += o.Input
	t.Output += o.Output
	t.CacheRead += o.CacheRead
	t.CacheWrite += o.CacheWrite
	t.Reasoning += o.Reasoning
	t.Total += o.Total
}

// top picks the model with the highest cost, or the most tokens when nothing is priced.
func top(cost map[string]float64, tokens map[string]int64) *string {
	best, bestCost, bestTok := "", -1.0, int64(-1)
	for m, tok := range tokens {
		c := cost[m]
		if c > bestCost || (c == bestCost && (tok > bestTok || (tok == bestTok && m < best))) {
			best, bestCost, bestTok = m, c, tok
		}
	}
	if best == "" {
		return nil
	}
	return &best
}
