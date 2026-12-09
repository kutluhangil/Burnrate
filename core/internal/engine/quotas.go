package engine

import (
	"context"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/forecast"
	"github.com/kutluhangil/Burnrate/core/internal/quota"
)

// Quota polling: soon after start, then every quotaEvery, waiting longer while a service
// rate-limits. The Claude endpoint in particular limits clients that ask often.
const (
	quotaFirst = 3 * time.Second
	quotaEvery = 15 * time.Minute
	quotaSlow  = time.Hour
)

// pollQuotas sends a report on out after every round until ctx is done. A provider that could
// not be read this round keeps its last known windows, so a hiccup does not blank the panel.
func (e *Engine) pollQuotas(ctx context.Context, out chan<- quota.Report) {
	last := map[string]quota.Provider{}
	wait := quotaFirst
	for {
		select {
		case <-ctx.Done():
			return
		case <-time.After(wait):
		}
		r := quota.Fetch(ctx, e.opt.QuotaFetchers, e.opt.Now())
		wait = quotaEvery
		if mergeLastQuotas(&r, last) {
			wait = quotaSlow
		}
		select {
		case out <- r:
		case <-ctx.Done():
			return
		}
	}
}

// mergeLastQuotas preserves prior windows and plan when a provider fails transiently,
// and ensures Windows is never nil (which would marshal as JSON null).
func mergeLastQuotas(r *quota.Report, last map[string]quota.Provider) (limited bool) {
	for i, p := range r.Providers {
		if p.State == quota.StateLimited {
			limited = true
		}
		if p.State != quota.StateOK && len(p.Windows) == 0 {
			if prev, ok := last[p.ID]; ok {
				if len(prev.Windows) > 0 {
					r.Providers[i].Windows = prev.Windows
				}
				if r.Providers[i].Plan == "" {
					r.Providers[i].Plan = prev.Plan
				}
			}
		}
		if r.Providers[i].Windows == nil {
			r.Providers[i].Windows = []quota.Window{}
		}
		if p.State == quota.StateOK {
			last[p.ID] = r.Providers[i]
		}
	}
	return limited
}

// rememberQuota keeps the report's windows with a reset, so snapshots can say what each spent.
func (e *Engine) rememberQuota(r quota.Report) {
	var anchors []forecast.Anchor
	for _, p := range r.Providers {
		for _, w := range p.Windows {
			if w.ResetsAt != nil {
				anchors = append(anchors, forecast.Anchor{Provider: p.ID, Window: w.ID, ResetsAt: *w.ResetsAt})
			}
		}
	}
	e.mu.Lock()
	e.quotaAnchors = anchors
	e.mu.Unlock()
}
