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

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

// Version changes whenever the stored layout or what a source counts changes; an older file is
// rebuilt by rescanning. 2: an unprompted Codex session no longer adds active time. 3: an
// Antigravity sub-agent counts toward the conversation that started it, not as a session of its own.
// 4: a session keeps the project it started in (a mid-session `cd` no longer moves it).
const Version = 4

// Gap is the longest pause inside a session that still counts as active time.
const Gap = 5 * time.Minute

type Ledger struct {
	Version int
	Files   map[string]File        // by path
	Seen    map[uint64]struct{}    // record keys already counted
	Days    map[string]*Day        // by local date, YYYY-MM-DD
	Sources map[string]SourceState // last scan outcome per provider
	// ProjectsFilled is set once every record is also filed by project. Ledgers written before
	// projects were kept lack it; scan.FillProjects reads the logs again once to catch up.
	ProjectsFilled bool
	Series         map[int64]*Slot     // recent usage by slot start (Unix seconds)
	Sessions       map[string]*Session // recent sessions by provider and id
	// SeriesFilled is set once recent records are also in Series and Sessions; ledgers written
	// before 0.6 lack it and scan.FillSeries catches up the same way.
	SeriesFilled bool

	loc *time.Location
	now func() time.Time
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
	Projects map[string]map[string]*Tokens // project folder name → ModelKey → usage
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
		Version:  Version,
		Files:    map[string]File{},
		Seen:     map[uint64]struct{}{},
		Days:     map[string]*Day{},
		Sources:  map[string]SourceState{},
		Series:   map[int64]*Slot{},
		Sessions: map[string]*Session{},

		ProjectsFilled: true,
		SeriesFilled:   true,
		loc:            loc,
		now:            time.Now,
	}
}

// SetClock sets what "now" is for keeping recent usage (tests).
func (l *Ledger) SetClock(now func() time.Time) { l.now = now }

// backupSuffix names the ledger before the last save, asideSuffix one that could not be used.
const (
	backupSuffix = ".bak"
	asideSuffix  = ".unused"
	tempPattern  = ".ledger-*"
)

// Load reads a ledger from path. A missing one gives an empty ledger. An unreadable or outdated one
// is set aside, never written over: it may be all that is left of days whose logs are gone. The
// backup then takes its place if it can. rebuilt reports an empty ledger, so the caller knows a
// full scan follows.
func Load(path string, loc *time.Location) (l *Ledger, rebuilt bool, err error) {
	removeLeftovers(path)
	stored, err := read(path)
	if errors.Is(err, fs.ErrNotExist) {
		return New(loc), true, nil
	}
	if err != nil {
		broken := err
		_ = os.Rename(path, path+asideSuffix)
		if stored, err = read(path + backupSuffix); err != nil {
			return New(loc), true, fmt.Errorf("ledger: %w; starting over from the logs", broken)
		}
		err = fmt.Errorf("ledger: %w; using the backup", broken)
	}
	stored.loc = loc
	stored.now = time.Now
	stored.repairMaps()
	return stored, false, err
}

func read(path string) (*Ledger, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var l Ledger
	if err := gob.NewDecoder(f).Decode(&l); err != nil {
		return nil, err
	}
	if l.Version != Version {
		return nil, fmt.Errorf("version %d instead of %d", l.Version, Version)
	}
	return &l, nil
}

// removeLeftovers deletes what a save killed halfway left behind. A young one may belong to another
// process that is saving right now.
func removeLeftovers(path string) {
	left, _ := filepath.Glob(filepath.Join(filepath.Dir(path), tempPattern))
	for _, p := range left {
		if info, err := os.Stat(p); err == nil && time.Since(info.ModTime()) > time.Hour {
			_ = os.Remove(p)
		}
	}
}

// repairMaps initializes nil maps left behind by encoding/gob (which omits empty maps).
func (l *Ledger) repairMaps() {
	if l.Files == nil {
		l.Files = map[string]File{}
	}
	if l.Seen == nil {
		l.Seen = map[uint64]struct{}{}
	}
	if l.Days == nil {
		l.Days = map[string]*Day{}
	}
	if l.Sources == nil {
		l.Sources = map[string]SourceState{}
	}
	if l.Series == nil {
		l.Series = map[int64]*Slot{}
	}
	if l.Sessions == nil {
		l.Sessions = map[string]*Session{}
	}
	for _, slot := range l.Series {
		if slot != nil && slot.Providers == nil {
			slot.Providers = map[string]*SlotUsage{}
		}
		for _, su := range slot.Providers {
			if su != nil && su.Models == nil {
				su.Models = map[string]*Tokens{}
			}
		}
	}
	for _, s := range l.Sessions {
		if s != nil && s.Models == nil {
			s.Models = map[string]*Tokens{}
		}
	}
	for _, d := range l.Days {
		if d == nil {
			continue
		}
		if d.Providers == nil {
			d.Providers = map[string]*ProviderDay{}
		}
		for _, pd := range d.Providers {
			if pd == nil {
				continue
			}
			if pd.Models == nil {
				pd.Models = map[string]*Tokens{}
			}
			if pd.Sessions == nil {
				pd.Sessions = map[string]struct{}{}
			}
		}
	}
}

// Save writes the ledger atomically and keeps the one before it as the backup.
func (l *Ledger) Save(path string) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), tempPattern)
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := gob.NewEncoder(tmp).Encode(l); err != nil {
		tmp.Close()
		return fmt.Errorf("ledger: encode: %w", err)
	}
	if err := tmp.Sync(); err != nil { // the rename must not reach the disk before the content
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	// A link, so that path names a whole ledger at every moment. Without links there is no backup.
	if _, err := os.Stat(path); err == nil {
		_ = os.Remove(path + backupSuffix)
		_ = os.Link(path, path+backupSuffix)
	}
	return os.Rename(tmp.Name(), path)
}

// Location is the time zone days are filed in.
func (l *Ledger) Location() *time.Location { return l.loc }

// Apply adds one read of one file. Records whose key was already counted are dropped.
func (l *Ledger) Apply(provider, path string, res sources.Result) {
	// A session belongs to the project it started in: Claude logs the current folder on every
	// line, and a `cd` mid-session must not move the session's later work elsewhere.
	project := res.Project
	if prev, ok := l.Files[path]; ok && prev.Project != "" {
		project = prev.Project
	}
	for _, r := range res.Records {
		if !r.Usage.Plausible() {
			continue
		}
		if r.Key != 0 {
			if _, dup := l.Seen[r.Key]; dup {
				continue
			}
			l.Seen[r.Key] = struct{}{}
		}
		pd := l.providerDay(provider, l.date(r.At))
		key := ModelKey(r.Model, pricing.Bucket(r.Prompt))
		count(pd.Models, key, r.Usage)
		if l.ProjectsFilled {
			pd.addProject(project, key, r.Usage)
		}
		if l.SeriesFilled {
			l.addRecent(provider, project, r, key, l.now())
		}
	}

	last := res.Cursor.LastEvent
	for _, e := range res.Events {
		if e.Session != "" {
			l.providerDay(provider, l.date(e.At)).Sessions[e.Session] = struct{}{}
			if l.SeriesFilled {
				l.touchSession(provider, e.Session, project, e.At, l.now())
			}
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

// FillProjects files the records of one full read of path by project only, for ledgers kept
// before projects were. Only records already in the totals count (the file may have grown since
// the last scan); seen drops records already filed during this catch-up.
func (l *Ledger) FillProjects(provider, path string, res sources.Result, seen map[uint64]struct{}) {
	file := l.Files[path]
	project := res.Project
	if project == "" {
		project = file.Project
	}
	if project == "" {
		return
	}
	for _, r := range res.Records {
		if r.Key != 0 {
			if _, counted := l.Seen[r.Key]; !counted {
				continue
			}
			if _, dup := seen[r.Key]; dup {
				continue
			}
			seen[r.Key] = struct{}{}
		} else if r.At.After(file.Cursor.LastEvent) {
			continue
		}
		l.providerDay(provider, l.date(r.At)).addProject(project, ModelKey(r.Model, pricing.Bucket(r.Prompt)), r.Usage)
	}
}

func (pd *ProviderDay) addProject(project, key string, u pricing.Usage) {
	if project == "" {
		return
	}
	if pd.Projects == nil {
		pd.Projects = map[string]map[string]*Tokens{}
	}
	models := pd.Projects[project]
	if models == nil {
		models = map[string]*Tokens{}
		pd.Projects[project] = models
	}
	count(models, key, u)
}

// count adds one request's usage under key.
func count(models map[string]*Tokens, key string, u pricing.Usage) {
	t := models[key]
	if t == nil {
		t = &Tokens{}
		models[key] = t
	}
	t.add(&Tokens{Usage: u, Requests: 1})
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
		changed = renameKeys(pd.Models, rename) || changed
		for _, models := range pd.Projects {
			changed = renameKeys(models, rename) || changed
		}
	}
	return changed
}

func renameKeys(models map[string]*Tokens, rename func(string) string) bool {
	changed := false
	for key, t := range models {
		m, bucket := SplitModelKey(key)
		to := ModelKey(rename(m), bucket)
		if to == key {
			continue
		}
		delete(models, key)
		if dst := models[to]; dst != nil {
			dst.add(t)
		} else {
			models[to] = t
		}
		changed = true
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
