package forecast

import (
	"sort"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// MaxSessions is how many recent sessions a snapshot lists.
const MaxSessions = 20

// Recent lists the most recently active sessions, newest first, without their ids.
func Recent(l *ledger.Ledger, cat *pricing.Catalog, disabled ...string) []model.RecentSession {
	skip := map[string]bool{}
	for _, id := range disabled {
		skip[id] = true
	}
	rows := make([]*ledger.Session, 0, len(l.Sessions))
	for _, s := range l.Sessions {
		if !skip[s.Provider] && len(s.Models) > 0 {
			rows = append(rows, s)
		}
	}
	sort.Slice(rows, func(i, j int) bool {
		if !rows[i].Last.Equal(rows[j].Last) {
			return rows[i].Last.After(rows[j].Last)
		}
		return rows[i].Provider+rows[i].ID < rows[j].Provider+rows[j].ID
	})
	out := make([]model.RecentSession, 0, min(len(rows), MaxSessions))
	for _, s := range rows[:min(len(rows), MaxSessions)] {
		row := model.RecentSession{Provider: s.Provider, Project: s.Project, StartedAt: s.First, LastAt: s.Last}
		top := map[string]int64{}
		for key, t := range s.Models {
			name, bucket := ledger.SplitModelKey(key)
			n := t.Usage.Total()
			row.Tokens += n
			top[pricing.Normalize(name)] += n
			if usd, ok := cat.Cost(name, bucket, t.Usage); ok {
				row.Cost += usd
			} else {
				row.UnpricedTokens += n
			}
		}
		for name, n := range top {
			if n > top[row.Model] || (n == top[row.Model] && name < row.Model) {
				row.Model = name
			}
		}
		out = append(out, row)
	}
	return out
}
