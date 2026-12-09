package forecast

import (
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

// An hour of sub-agent spending that does not look like this user's other hours: an agent left
// running after the person stopped watching. A fixed token figure is wrong for everyone (a heavy
// user trips it every afternoon, a light one never), so the yardstick is the user's own median
// agent hour. Main-thread work is never flagged: somebody is watching that.
const (
	BurstWindow     = time.Hour
	minProfileHours = 6       // the fewest samples a median still means something over
	burstFactor     = 4.0     // times a typical agent hour
	minBurstTokens  = 200_000 // below this the ratio is not evidence of anything
)

// Burst finds the largest out-of-character agent hour in [now-1h, now) across providers.
func Burst(series map[string]*Series, now time.Time) *model.Burst {
	var best *model.Burst
	ids := make([]string, 0, len(series))
	for id := range series {
		ids = append(ids, id)
	}
	sort.Strings(ids)
	for _, id := range ids {
		if b := burst(series[id], id, now); b != nil && (best == nil || b.Factor > best.Factor) {
			best = b
		}
	}
	return best
}

func burst(s *Series, provider string, now time.Time) *model.Burst {
	since := now.Add(-BurstWindow)
	b := model.Burst{Provider: provider, Since: since}
	for _, p := range s.span(since, now) {
		if p.Agent == 0 {
			continue
		}
		b.Tokens += p.Agent
		// The slot's cost is split by the agent's share of its tokens.
		if p.Tokens > 0 {
			share := float64(p.Agent) / float64(p.Tokens)
			b.Cost += p.USD * share
			b.UnpricedTokens += int64(float64(p.Unpriced) * share)
		}
	}
	if b.Tokens < minBurstTokens {
		return nil
	}
	typical, ok := typicalAgentHour(s, since)
	if !ok {
		return nil
	}
	b.Factor = round1(float64(b.Tokens) / float64(typical))
	if b.Factor < burstFactor {
		return nil
	}
	return &b
}

// typicalAgentHour is the lower median of agent tokens per hour before `before`, counting only
// hours with agent work: idle hours would put the median at zero and make every call a burst.
func typicalAgentHour(s *Series, before time.Time) (int64, bool) {
	hours := map[int64]int64{}
	for _, p := range s.span(time.Unix(0, 0), before) {
		if p.Agent > 0 {
			hours[p.Start-p.Start%3600] += p.Agent
		}
	}
	if len(hours) < minProfileHours {
		return 0, false
	}
	totals := make([]int64, 0, len(hours))
	for _, n := range hours {
		totals = append(totals, n)
	}
	sort.Slice(totals, func(i, j int) bool { return totals[i] < totals[j] })
	return max(totals[(len(totals)-1)/2], 1), true
}
