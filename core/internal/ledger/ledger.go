// Package ledger keeps what has been read: daily token totals per provider and model, the
// minutes with activity, sessions, read cursors and the keys of records already counted.
//
// Daily totals are never removed when a log file disappears, so history survives log
// pruning. Prices are not stored: costs are computed at report time from token counts.
package ledger

import (
	"encoding/gob"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/pricing"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources"
)

// Version changes whenever the stored layout changes; an older file is rebuilt by rescanning.
const Version = 1

// Gap is the longest pause inside a session that still counts as active time.
const Gap = 5 * time.Minute

type Ledger struct {
	Version int
	Files   map[string]File        // by path
	Seen    map[uint64]struct{}    // record keys already counted
	Days    map[string]*Day        // by local date, YYYY-MM-DD
	Sources map[string]SourceState // last scan outcome per provider

	loc *time.Location
}

type File struct {
	Provider string
	Cursor   sources.Cursor
	Project  string
}

type Day struct {
	Providers map[string]*ProviderDay
}

type ProviderDay struct {
	Models   map[string]*Tokens // by ModelKey(model, bucket)
	Minutes  Minutes
	Sessions map[string]struct{}
}

// Tokens is the usage of one model in one prompt-size bucket on one day.
type Tokens struct {
	pricing.Usage
	Requests int64
}

type SourceState struct {
	State   string // model.Source* constant
	Files   int
	Skipped int
	Error   string
}

// New returns an empty ledger that files days in loc.
func New(loc *time.Location) *Ledger {
	return &Ledger{
		Version: Version,
		Files:   map[string]File{},
		Seen:    map[uint64]struct{}{},
		Days:    map[string]*Day{},
		Sources: map[string]SourceState{},
		loc:     loc,
	}
}

// Load reads a ledger from path. A missing, unreadable or outdated file gives an empty ledger;
// rebuilt reports that, so the caller knows a full scan follows.
func Load(path string, loc *time.Location) (l *Ledger, rebuilt bool, err error) {
	f, err := os.Open(path)
	if errors.Is(err, fs.ErrNotExist) {
		return New(loc), true, nil
	}
	if err != nil {
		return New(loc), true, err
	}
	defer f.Close()
	var stored Ledger
	if err := gob.NewDecoder(f).Decode(&stored); err != nil || stored.Version != Version {
		return New(loc), true, nil
	}
	stored.loc = loc
	if stored.Sources == nil {
		stored.Sources = map[string]SourceState{}
	}
	return &stored, false, nil
}

// Save writes the ledger atomically.
func (l *Ledger) Save(path string) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), ".ledger-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := gob.NewEncoder(tmp).Encode(l); err != nil {
		tmp.Close()
		return fmt.Errorf("ledger: encode: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

// Location is the time zone days are filed in.
func (l *Ledger) Location() *time.Location { return l.loc }

// Apply adds one read of one file. Records whose key was already counted are dropped.
func (l *Ledger) Apply(provider, path string, res sources.Result) {
	project := res.Project
	if prev, ok := l.Files[path]; ok && project == "" {
		project = prev.Project
	}
	for _, r := range res.Records {
		if r.Key != 0 {
			if _, dup := l.Seen[r.Key]; dup {
				continue
			}
			l.Seen[r.Key] = struct{}{}
		}
		pd := l.providerDay(provider, l.date(r.At))
		key := ModelKey(r.Model, pricing.Bucket(r.Prompt))
		t := pd.Models[key]
		if t == nil {
			t = &Tokens{}
			pd.Models[key] = t
		}
		t.Input += r.Usage.Input
		t.Output += r.Usage.Output
		t.CacheRead += r.Usage.CacheRead
		t.CacheWrite5m += r.Usage.CacheWrite5m
		t.CacheWrite1h += r.Usage.CacheWrite1h
		t.Reasoning += r.Usage.Reasoning
		t.Requests++
	}

	last := res.Cursor.LastEvent
	for _, e := range res.Events {
		if e.Session != "" {
			l.providerDay(provider, l.date(e.At)).Sessions[e.Session] = struct{}{}
		}
		from := e.At
		if !last.IsZero() && !e.At.Before(last) && e.At.Sub(last) <= Gap {
			from = last
		}
		l.markActive(provider, from, e.At)
		if last.IsZero() || !e.At.Before(last) || last.Sub(e.At) > Gap {
			last = e.At
		}
	}
	res.Cursor.LastEvent = last
	l.Files[path] = File{Provider: provider, Cursor: res.Cursor, Project: project}
}

// Forget drops cursors of files that no longer exist. Their daily totals stay.
func (l *Ledger) Forget(present map[string]bool, provider string) {
	for path, f := range l.Files {
		if f.Provider == provider && !present[path] {
			delete(l.Files, path)
		}
	}
}

// SortedDates returns every date with data, oldest first.
func (l *Ledger) SortedDates() []string {
	dates := make([]string, 0, len(l.Days))
	for d := range l.Days {
		dates = append(dates, d)
	}
	sort.Strings(dates)
	return dates
}

// markActive marks every minute from a to b (inclusive) as active.
func (l *Ledger) markActive(provider string, a, b time.Time) {
	for m := a.Unix() / 60; m <= b.Unix()/60; m++ {
		t := time.Unix(m*60, 0).In(l.loc)
		l.providerDay(provider, t.Format(time.DateOnly)).Minutes.Set(t.Hour()*60 + t.Minute())
	}
}

func (l *Ledger) date(t time.Time) string { return t.In(l.loc).Format(time.DateOnly) }

func (l *Ledger) providerDay(provider, date string) *ProviderDay {
	d := l.Days[date]
	if d == nil {
		d = &Day{Providers: map[string]*ProviderDay{}}
		l.Days[date] = d
	}
	pd := d.Providers[provider]
	if pd == nil {
		pd = &ProviderDay{Models: map[string]*Tokens{}, Sessions: map[string]struct{}{}}
		d.Providers[provider] = pd
	}
	return pd
}

// ModelKey joins a model name and a prompt-size bucket.
func ModelKey(model string, bucket int) string { return model + "#" + strconv.Itoa(bucket) }

// RenameModels re-files one provider's stored models under rename(model), merging the totals of
// models that now share a name. It lets an alias learned later reprice history without a rescan.
// It reports whether anything changed.
func (l *Ledger) RenameModels(provider string, rename func(string) string) bool {
	changed := false
	for _, day := range l.Days {
		pd := day.Providers[provider]
		if pd == nil {
			continue
		}
		for key, t := range pd.Models {
			m, bucket := SplitModelKey(key)
			to := ModelKey(rename(m), bucket)
			if to == key {
				continue
			}
			delete(pd.Models, key)
			if dst := pd.Models[to]; dst != nil {
				dst.add(t)
			} else {
				pd.Models[to] = t
			}
			changed = true
		}
	}
	return changed
}

func (t *Tokens) add(o *Tokens) {
	t.Input += o.Input
	t.Output += o.Output
	t.CacheRead += o.CacheRead
	t.CacheWrite5m += o.CacheWrite5m
	t.CacheWrite1h += o.CacheWrite1h
	t.Reasoning += o.Reasoning
	t.Requests += o.Requests
}

// SplitModelKey reverses ModelKey.
func SplitModelKey(key string) (model string, bucket int) {
	for i := len(key) - 1; i >= 0; i-- {
		if key[i] == '#' {
			b, err := strconv.Atoi(key[i+1:])
			if err == nil {
				return key[:i], b
			}
			break
		}
	}
	return key, 0
}
