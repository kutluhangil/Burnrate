package engine

import (
	"context"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/quota"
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
		for i, p := range r.Providers {
			if p.State == quota.StateLimited {
				wait = quotaSlow
			}
			if p.State != quota.StateOK && len(p.Windows) == 0 {
				r.Providers[i].Windows = last[p.ID].Windows
			}
			if p.State == quota.StateOK {
				last[p.ID] = p
			}
		}
		select {
		case out <- r:
		case <-ctx.Done():
			return
		}
	}
}
