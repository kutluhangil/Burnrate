// Package report turns the ledger into snapshots: totals per period and provider, costs at
// current prices, active time and the daily series.
package report

import (
	"sort"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/ledger"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/pricing"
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
	}
}

// Build makes a full snapshot.
func Build(l *ledger.Ledger, cat *pricing.Catalog, now time.Time) model.Snapshot {
	now = now.In(l.Location())
	s := model.EmptySnapshot(now)
	today := now.Format(time.DateOnly)
	for id, start := range Starts(now) {
		s.Periods[id] = Range(l, cat, start, today)
	}
	s.Daily = daily(l, cat)
	s.Coverage = coverage(l, cat)
	return s
}

// Range totals the days from start to end inclusive (YYYY-MM-DD; an empty start means all).
func Range(l *ledger.Ledger, cat *pricing.Catalog, start, end string) model.Period {
	type acc struct {
		model.ProviderTotal
		modelCost map[string]float64
		modelTok  map[string]int64
		sessions  map[string]struct{}
	}
	providers := map[string]*acc{}
	allSessions := map[string]struct{}{}
	var activeAll int64

	for _, date := range l.SortedDates() {
		if (start != "" && date < start) || date > end {
			continue
		}
		var dayMinutes ledger.Minutes
		for id, pd := range l.Days[date].Providers {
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
			a.ActiveS += int64(pd.Minutes.Count()) * 60
			dayMinutes = dayMinutes.Or(pd.Minutes)
			for sid := range pd.Sessions {
				a.sessions[id+"\x00"+sid] = struct{}{}
				allSessions[id+"\x00"+sid] = struct{}{}
			}
		}
		activeAll += int64(dayMinutes.Count()) * 60
	}

	p := model.Period{ByProvider: []model.ProviderTotal{}, ActiveS: activeAll, Sessions: len(allSessions)}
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

func daily(l *ledger.Ledger, cat *pricing.Catalog) []model.Day {
	days := []model.Day{}
	for _, date := range l.SortedDates() {
		d := model.Day{Date: date, Providers: map[string]model.DayEntry{}}
		for id, pd := range l.Days[date].Providers {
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

func coverage(l *ledger.Ledger, cat *pricing.Catalog) model.Coverage {
	c := model.Coverage{UnpricedModels: []string{}, Sources: map[string]string{}}
	seen := map[string]bool{}
	for _, d := range l.Days {
		for _, pd := range d.Providers {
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
