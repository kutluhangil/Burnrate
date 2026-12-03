package main

import (
	"encoding/csv"
	"fmt"
	"math"
	"slices"
	"strings"
)

// dailyCSV writes the daily totals, one row per day and tool, like the other apps.
func dailyCSV(s *snapshot) string {
	var b strings.Builder
	w := csv.NewWriter(&b)
	_ = w.Write([]string{"date", "tool", "cost_usd", "tokens", "active_minutes"})
	for _, d := range s.Daily {
		ids := make([]string, 0, len(d.Providers))
		for id := range d.Providers {
			ids = append(ids, id)
		}
		slices.Sort(ids)
		for _, id := range ids {
			e := d.Providers[id]
			_ = w.Write([]string{d.Date, id, fmt.Sprintf("%.4f", e.Cost), fmt.Sprint(e.Tokens),
				fmt.Sprint(int(math.Round(float64(e.ActiveS) / 60)))})
		}
	}
	w.Flush()
	return b.String()
}
