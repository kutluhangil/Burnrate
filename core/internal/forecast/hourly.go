package forecast

import (
	"slices"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

const hourlySpan = 24 // clock hours, the running one included

// Hourly folds every provider's slots into clock hours: the last 24 of them, and the medians over
// all the kept hours with usage. Nil without any.
func Hourly(series map[string]*Series, now time.Time) *model.Hourly {
	hours := map[int64]*model.Hour{}
	for _, s := range series {
		for _, p := range s.points {
			start := hourStart(time.Unix(p.Start, 0).In(now.Location()))
			h := hours[start.Unix()]
			if h == nil {
				h = &model.Hour{Start: start}
				hours[start.Unix()] = h
			}
			h.Cost += p.USD
			h.UnpricedTokens += p.Unpriced
			h.Tokens += p.Tokens
		}
	}
	oldest := hourStart(now).Add(-(hourlySpan - 1) * time.Hour)
	out := &model.Hourly{Hours: []model.Hour{}}
	var costs []float64
	var tokens []int64
	for _, h := range hours {
		if h.Tokens == 0 {
			continue
		}
		tokens = append(tokens, h.Tokens)
		if h.Cost > 0 {
			costs = append(costs, h.Cost)
		}
		if !h.Start.Before(oldest) {
			out.Hours = append(out.Hours, *h)
		}
	}
	if len(tokens) == 0 {
		return nil
	}
	out.TypicalCost, out.TypicalTokens = lowerMedian(costs), lowerMedian(tokens)
	slices.SortFunc(out.Hours, func(a, b model.Hour) int { return a.Start.Compare(b.Start) })
	return out
}

// hourStart is the start of t's clock hour in its own time zone, half-hour offsets included.
func hourStart(t time.Time) time.Time {
	return t.Add(-time.Duration(t.Minute())*time.Minute - time.Duration(t.Second())*time.Second - time.Duration(t.Nanosecond()))
}

func lowerMedian[T int64 | float64](v []T) T {
	if len(v) == 0 {
		return 0
	}
	slices.Sort(v)
	return v[(len(v)-1)/2]
}
