package forecast

import (
	"testing"
	"time"
)

// agentHours puts n tokens of agent work in hour h before now, for each h.
func agentHours(tokens int64, hours ...int) []Point {
	var out []Point
	for _, h := range hours {
		out = append(out, Point{Start: now.Add(-time.Duration(h) * time.Hour).Unix(), Tokens: tokens, Agent: tokens, USD: float64(tokens) / 1e6})
	}
	return out
}

func current(tokens int64) Point {
	return Point{Start: now.Add(-30 * time.Minute).Unix(), Tokens: tokens, Agent: tokens, USD: float64(tokens) / 1e6}
}

func history(tokens int64) []Point { return agentHours(tokens, 30, 50, 70, 90, 110, 130) }

func TestBurstNeedsAgentWorkAndAProfile(t *testing.T) {
	if b := Burst(map[string]*Series{}, now); b != nil {
		t.Errorf("empty: %+v", b)
	}
	main := NewSeries(append(history(50_000), Point{Start: now.Add(-30 * time.Minute).Unix(), Tokens: 5_000_000})...)
	if b := Burst(map[string]*Series{"claude": main}, now); b != nil {
		t.Errorf("main-thread work flagged: %+v", b)
	}
	first := NewSeries(current(5_000_000))
	if b := Burst(map[string]*Series{"claude": first}, now); b != nil {
		t.Errorf("a first-ever agent hour called unusual: %+v", b)
	}
}

func TestAnHourFarPastThisUsersOwnProfileIsReported(t *testing.T) {
	s := NewSeries(append(history(50_000), current(400_000))...)
	b := Burst(map[string]*Series{"claude": s}, now)
	if b == nil || b.Provider != "claude" || b.Tokens != 400_000 || b.Factor != 8 || !b.Since.Equal(now.Add(-time.Hour)) {
		t.Fatalf("burst %+v", b)
	}
	if b.Cost < 0.39 || b.Cost > 0.41 {
		t.Fatalf("cost %v", b.Cost)
	}
}

func TestTheSameSpendIsABurstForALightUserOnly(t *testing.T) {
	heavy := NewSeries(append(history(300_000), current(400_000))...)
	if b := Burst(map[string]*Series{"claude": heavy}, now); b != nil {
		t.Fatalf("heavy user flagged: %+v", b)
	}
}

func TestAQuietUsersOrdinaryCallIsNotABurst(t *testing.T) {
	s := NewSeries(append(history(1_000), current(150_000))...)
	if b := Burst(map[string]*Series{"claude": s}, now); b != nil {
		t.Fatalf("burst %+v below the token floor", b)
	}
}

func TestOneRunawayInTheHistoryDoesNotHideTheNext(t *testing.T) {
	pts := append(history(50_000), agentHours(10_000_000, 150)...)
	s := NewSeries(append(pts, current(400_000))...)
	if b := Burst(map[string]*Series{"claude": s}, now); b == nil {
		t.Fatal("a past runaway raised the baseline and hid this one")
	}
}

func TestTheCurrentHourIsNotPartOfItsOwnBaseline(t *testing.T) {
	// Five past hours only: the current one must not count as the sixth.
	s := NewSeries(append(agentHours(50_000, 30, 50, 70, 90, 110), current(400_000))...)
	if b := Burst(map[string]*Series{"claude": s}, now); b != nil {
		t.Fatalf("burst %+v with five hours of history", b)
	}
}

func TestUnpricedAgentTokensAreCarriedApart(t *testing.T) {
	c := current(400_000)
	c.USD, c.Unpriced = 0, 400_000
	s := NewSeries(append(history(50_000), c)...)
	b := Burst(map[string]*Series{"codex": s}, now)
	if b == nil || b.Cost != 0 || b.UnpricedTokens != 400_000 {
		t.Fatalf("burst %+v", b)
	}
}
