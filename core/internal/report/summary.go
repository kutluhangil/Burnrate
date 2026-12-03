package report

import (
	"fmt"
	"io"
	"strings"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
)

var periodLabels = map[string]string{
	"today": "Today", "week": "This week", "month": "This month", "year": "This year", "all": "All",
}

// Row is one labelled line of the summary table.
type Row struct {
	Label  string
	Period model.Period
}

// Rows returns the five periods of a snapshot in display order.
func Rows(s model.Snapshot) []Row {
	rows := make([]Row, 0, len(model.PeriodIDs))
	for _, id := range model.PeriodIDs {
		rows = append(rows, Row{Label: periodLabels[id], Period: s.Periods[id]})
	}
	return rows
}

// WriteSummary prints the period table and, for the widest row, the per-provider split.
func WriteSummary(w io.Writer, rows []Row, s model.Snapshot) {
	fmt.Fprintf(w, "%-12s %12s %10s %10s %9s\n", "", "API cost", "Tokens", "Active", "Sessions")
	for _, r := range rows {
		p := r.Period
		fmt.Fprintf(w, "%-12s %12s %10s %10s %9d\n", r.Label, Money(p.Cost), Tokens(p.Tokens.Total), Duration(p.ActiveS), p.Sessions)
	}
	all := s.Periods["all"]
	if len(all.ByProvider) > 0 {
		fmt.Fprintf(w, "\n%-12s %12s %10s %10s  %s\n", "All, by tool", "API cost", "Tokens", "Active", "Top model")
		for _, pt := range all.ByProvider {
			topModel := "-"
			if pt.TopModel != nil {
				topModel = *pt.TopModel
			}
			fmt.Fprintf(w, "%-12s %12s %10s %10s  %s\n", pt.ID, Money(pt.Cost), Tokens(pt.Tokens.Total), Duration(pt.ActiveS), topModel)
		}
	}
	if len(s.Coverage.UnpricedModels) > 0 {
		fmt.Fprintf(w, "\nNo price for: %s (%s tokens, not in the cost)\n",
			strings.Join(s.Coverage.UnpricedModels, ", "), Tokens(all.UnpricedTokens))
	}
	fmt.Fprintln(w, "\nEstimated at API list prices from local logs; not a bill.")
}

// Money formats USD with thousands separators: $1,523.13.
func Money(v float64) string {
	cents := int64(v*100 + 0.5)
	whole, frac := cents/100, cents%100
	s := fmt.Sprintf("%d", whole)
	for i := len(s) - 3; i > 0; i -= 3 {
		s = s[:i] + "," + s[i:]
	}
	return fmt.Sprintf("$%s.%02d", s, frac)
}

// Tokens formats a count compactly: 950, 12.3K, 245M, 3.9B.
func Tokens(n int64) string {
	f := float64(n)
	switch {
	case n >= 1e9:
		return trim(f/1e9) + "B"
	case n >= 1e6:
		return trim(f/1e6) + "M"
	case n >= 1e3:
		return trim(f/1e3) + "K"
	}
	return fmt.Sprintf("%d", n)
}

func trim(v float64) string {
	if v >= 100 {
		return fmt.Sprintf("%.0f", v)
	}
	return strings.TrimSuffix(fmt.Sprintf("%.1f", v), ".0")
}

// Duration formats seconds as "61h 20m" or "12m".
func Duration(s int64) string {
	h, m := s/3600, (s%3600)/60
	if h == 0 {
		return fmt.Sprintf("%dm", m)
	}
	return fmt.Sprintf("%dh %02dm", h, m)
}
