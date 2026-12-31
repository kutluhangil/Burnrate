// Package engine holds the ledger, the price catalog and the sources, and keeps them in step:
// full scans for json/summary, and the long-running watch loop for the apps.
package engine

import (
	"context"
	"slices"
	"sync"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/forecast"
	"github.com/kutluhangil/Burnrate/core/internal/fx"
	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/quota"
	"github.com/kutluhangil/Burnrate/core/internal/report"
	"github.com/kutluhangil/Burnrate/core/internal/scan"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Options struct {
	LedgerPath string
	CacheDir   string
	Online     bool             // refresh prices from models.dev
	Rates      bool             // refresh exchange rates from frankfurter.dev (needs Online)
	Rescan     bool             // ignore the stored ledger
	Disabled   []string         // provider ids turned off in settings
	Location   *time.Location   // time zone days are filed in
	Now        func() time.Time // clock, for tests
	Sources    []sources.Source // readers, in display order
	Progress   scan.Progress    // full-scan progress, may be nil
	// QuotaFetchers read subscription limits during Watch; nil leaves quotas off.
	QuotaFetchers []quota.Fetcher
	// Limits reads the limits measured on this machine into every snapshot; nil leaves them out.
	Limits *limits.Reader
	// Plans maps provider ids to the plan the user picked, for plan-based limit estimates.
	Plans map[string]string
}

type Engine struct {
	opt Options
	mu  sync.Mutex
	l   *ledger.Ledger
	cat *pricing.Catalog
	fx  *fx.Rates
	// quotaAnchors are the windows of the last network quota round, priced into each snapshot.
	quotaAnchors []forecast.Anchor
	// dirty is set when the ledger changed since the last save.
	dirty bool
}

// Open loads the ledger and the prices kept on disk; it never waits for the network (see Refresh).
// Problems loading either are returned but never fatal: the engine then starts from the ledger's
// backup, an empty ledger or the embedded catalog.
func Open(opt Options) (*Engine, []error) {
	if opt.Location == nil {
		opt.Location = time.Local
	}
	if opt.Now == nil {
		opt.Now = time.Now
	}
	var errs []error
	l, _, err := ledger.Load(opt.LedgerPath, opt.Location)
	if err != nil {
		errs = append(errs, err)
	}
	if opt.Rescan {
		l = ledger.New(opt.Location)
	}
	l.SetClock(opt.Now)
	e := &Engine{opt: opt, l: l}
	for _, src := range opt.Sources {
		if r, ok := src.(sources.ModelRenamer); ok && l.RenameModels(src.ID(), r.RenameModel) {
			e.dirty = true
		}
	}
	_ = e.loadPrices(context.Background(), false) // without a download there is nothing to fail
	_ = e.loadRates(context.Background(), false)
	return e, errs
}

// Refresh downloads the prices and exchange rates that are over a day old, as far as the options
// allow it. What was loaded before stays when a download fails.
func (e *Engine) Refresh(ctx context.Context) (prices, rates error) {
	return e.loadPrices(ctx, e.opt.Online), e.loadRates(ctx, e.opt.Online && e.opt.Rates)
}

func (e *Engine) loadPrices(parent context.Context, online bool) error {
	ctx, cancel := context.WithTimeout(parent, 30*time.Second)
	defer cancel()
	cat, err := pricing.Load(ctx, e.opt.CacheDir, online)
	e.mu.Lock()
	e.cat = cat
	e.mu.Unlock()
	return err
}

func (e *Engine) loadRates(parent context.Context, online bool) error {
	ctx, cancel := context.WithTimeout(parent, 20*time.Second)
	defer cancel()
	r, err := fx.Load(ctx, e.opt.CacheDir, online)
	e.mu.Lock()
	e.fx = r
	e.mu.Unlock()
	return err
}

// outputPrice is the model's price per million output tokens, 0 when unknown.
func (e *Engine) outputPrice(name string) float64 {
	e.mu.Lock()
	defer e.mu.Unlock()
	price, _ := e.cat.Lookup(name)
	return price.Output
}

// enabled returns the sources not turned off.
func (e *Engine) enabled() []sources.Source {
	var out []sources.Source
	for _, s := range e.opt.Sources {
		if !slices.Contains(e.opt.Disabled, s.ID()) {
			out = append(out, s)
		}
	}
	return out
}

// ScanAll reads everything new from every enabled source and saves the ledger if it changed.
func (e *Engine) ScanAll() error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if scan.Run(e.l, e.enabled(), e.opt.Progress) > 0 {
		e.dirty = true
	}
	if !e.l.ProjectsFilled {
		scan.FillProjects(e.l, e.enabled())
		e.dirty = true
	}
	if !e.l.SeriesFilled {
		scan.FillSeries(e.l, e.enabled(), e.opt.Now())
		e.dirty = true
	}
	for _, id := range e.opt.Disabled {
		e.l.Sources[id] = ledger.SourceState{State: model.SourceDisabled}
	}
	return e.saveLocked()
}

// Save writes the ledger if it changed.
func (e *Engine) Save() error {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.saveLocked()
}

func (e *Engine) saveLocked() error {
	if !e.dirty {
		return nil
	}
	e.l.Prune(e.opt.Now())
	if err := e.l.Save(e.opt.LedgerPath); err != nil {
		return err
	}
	e.dirty = false
	return nil
}

// Snapshot reports every period at the current time.
func (e *Engine) Snapshot() model.Snapshot {
	e.mu.Lock()
	defer e.mu.Unlock()
	now := e.opt.Now()
	s := report.Build(e.l, e.cat, now, e.opt.Disabled...)
	if e.opt.Limits != nil {
		s.Limits = e.opt.Limits.Read(now, e.opt.Disabled...)
	}
	forecast.Apply(&s, e.l, e.cat, e.opt.Plans, now, e.opt.Disabled...)
	s.QuotaSpend = forecast.AnchorSpend(e.l, e.cat, e.quotaAnchors, now, e.opt.Disabled...)
	if e.fx != nil {
		s.FX = &model.FX{Date: e.fx.Date, Rates: e.fx.Rates}
	}
	return s
}

// LastDays totals the last n days, today included.
func (e *Engine) LastDays(n int) model.Period {
	e.mu.Lock()
	defer e.mu.Unlock()
	now := e.opt.Now().In(e.l.Location())
	start := now.AddDate(0, 0, -(n - 1)).Format(time.DateOnly)
	return report.Range(e.l, e.cat, start, now.Format(time.DateOnly), e.opt.Disabled...)
}
