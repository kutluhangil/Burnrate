// Package forecast turns the ledger's recent usage into what the limits do next: where each
// measured window is heading, a plan-based estimate for windows nobody measures, an hour of
// sub-agent spending that is out of character, and the recent sessions list.
//
// Everything here is an estimate and says so: paces and plan windows carry the derived badge.
package forecast

import (
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// Point is one provider's usage in one ledger slot.
type Point struct {
	Start    int64 // Unix seconds
	USD      float64
	Unpriced int64 // tokens of models without a known price
	Tokens   int64
	Agent    int64 // tokens sub-agents made
}

// Series is one provider's recent usage, oldest slot first.
type Series struct {
	points []Point
}

// BuildSeries prices the ledger's slots into one series per provider.
func BuildSeries(l *ledger.Ledger, cat *pricing.Catalog) map[string]*Series {
	out := map[string]*Series{}
	for _, start := range l.SlotStarts() {
		for id, su := range l.Series[start].Providers {
			p := Point{Start: start, Agent: su.AgentTokens}
			for key, t := range su.Models {
				name, bucket := ledger.SplitModelKey(key)
				n := t.Usage.Total()
				p.Tokens += n
				if usd, ok := cat.Cost(name, bucket, t.Usage); ok {
					p.USD += usd
				} else {
					p.Unpriced += n
				}
			}
			s := out[id]
			if s == nil {
				s = &Series{}
				out[id] = s
			}
			s.points = append(s.points, p)
		}
	}
	return out
}

// NewSeries builds a series from points in any order (tests).
func NewSeries(points ...Point) *Series {
	s := &Series{points: append([]Point(nil), points...)}
	sort.Slice(s.points, func(i, j int) bool { return s.points[i].Start < s.points[j].Start })
	return s
}

// span returns the points whose slot starts in [from, to).
func (s *Series) span(from, to time.Time) []Point {
	if s == nil {
		return nil
	}
	a, b := from.Unix(), to.Unix()
	lo := sort.Search(len(s.points), func(i int) bool { return s.points[i].Start >= a })
	hi := sort.Search(len(s.points), func(i int) bool { return s.points[i].Start >= b })
	if hi < lo {
		return nil
	}
	return s.points[lo:hi]
}

// Cost is the spending in [from, to); complete is false when part of it was in models without a price.
func (s *Series) Cost(from, to time.Time) (usd float64, complete bool) {
	complete = true
	for _, p := range s.span(from, to) {
		usd += p.USD
		if p.Unpriced > 0 {
			complete = false
		}
	}
	return usd, complete
}

// Tokens is every token in [from, to).
func (s *Series) Tokens(from, to time.Time) int64 {
	var n int64
	for _, p := range s.span(from, to) {
		n += p.Tokens
	}
	return n
}

func (s *Series) first() (int64, bool) {
	if s == nil || len(s.points) == 0 {
		return 0, false
	}
	return s.points[0].Start, true
}

// basis is the unit one forecast counts in. Cost is better (a thousand tokens of a small model
// are not a thousand of a large one), but Codex's limits sit beside records whose model may have
// no price; only ratios within one window are taken, so either unit is consistent.
type basis int

const (
	byCost basis = iota
	byTokens
)

// chooseBasis is false when the window holds nothing to relate a percentage to.
func (s *Series) chooseBasis(from, to time.Time) (basis, bool) {
	if usd, complete := s.Cost(from, to); complete && usd > 0 {
		return byCost, true
	}
	if s.Tokens(from, to) > 0 {
		return byTokens, true
	}
	return 0, false
}

func (s *Series) total(b basis, from, to time.Time) float64 {
	if b == byCost {
		usd, _ := s.Cost(from, to)
		return usd
	}
	return float64(s.Tokens(from, to))
}

func (p Point) value(b basis) float64 {
	if b == byCost {
		return p.USD
	}
	return float64(p.Tokens)
}
