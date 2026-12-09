package ledger

import (
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

// The series keeps usage in short slots for the recent past: limit forecasts need to know when
// within a window the spending happened, which daily totals cannot say. Sessions keep one
// summary per recent session for the sessions list. Both are pruned after Retention.
const (
	SlotLength = 15 * time.Minute
	Retention  = 35 * 24 * time.Hour // a monthly window, plus room for the forecast's look-back
)

// Slot is the usage of one SlotLength span, by provider.
type Slot struct {
	Providers map[string]*SlotUsage
}

// SlotUsage is one provider's usage in a slot. AgentTokens is the part sub-agents made.
type SlotUsage struct {
	Models      map[string]*Tokens // by ModelKey
	AgentTokens int64
}

// Session is what the sessions list shows of one session.
type Session struct {
	Provider string
	ID       string
	Project  string
	First    time.Time
	Last     time.Time
	Models   map[string]*Tokens // by ModelKey
}

// SlotStart is the start of the slot holding t, in Unix seconds.
func SlotStart(t time.Time) int64 {
	s := int64(SlotLength / time.Second)
	u := t.Unix()
	return u - ((u%s)+s)%s
}

func sessionKey(provider, id string) string { return provider + "\x00" + id }

// addRecent files one counted record in the series and its session, when it is recent enough.
func (l *Ledger) addRecent(provider, project string, r sources.Record, key string, now time.Time) {
	if now.Sub(r.At) > Retention {
		return
	}
	slot := l.Series[SlotStart(r.At)]
	if slot == nil {
		slot = &Slot{Providers: map[string]*SlotUsage{}}
		l.Series[SlotStart(r.At)] = slot
	}
	su := slot.Providers[provider]
	if su == nil {
		su = &SlotUsage{Models: map[string]*Tokens{}}
		slot.Providers[provider] = su
	}
	count(su.Models, key, r.Usage)
	if r.Agent {
		su.AgentTokens += r.Usage.Total()
	}
	if r.Session != "" {
		s := l.session(provider, r.Session, project, r.At)
		count(s.Models, key, r.Usage)
	}
}

// touchSession widens a recent session's span to include at.
func (l *Ledger) touchSession(provider, id, project string, at, now time.Time) {
	if id == "" || now.Sub(at) > Retention {
		return
	}
	l.session(provider, id, project, at)
}

func (l *Ledger) session(provider, id, project string, at time.Time) *Session {
	k := sessionKey(provider, id)
	s := l.Sessions[k]
	if s == nil {
		s = &Session{Provider: provider, ID: id, Project: project, First: at, Last: at, Models: map[string]*Tokens{}}
		l.Sessions[k] = s
	}
	if at.Before(s.First) {
		s.First = at
	}
	if at.After(s.Last) {
		s.Last = at
	}
	if s.Project == "" {
		s.Project = project
	}
	return s
}

// Prune drops slots and sessions older than Retention.
func (l *Ledger) Prune(now time.Time) {
	oldest := SlotStart(now.Add(-Retention))
	for start := range l.Series {
		if start < oldest {
			delete(l.Series, start)
		}
	}
	for k, s := range l.Sessions {
		if now.Sub(s.Last) > Retention {
			delete(l.Sessions, k)
		}
	}
}

// SlotStarts returns the starts of every kept slot, oldest first.
func (l *Ledger) SlotStarts() []int64 {
	out := make([]int64, 0, len(l.Series))
	for s := range l.Series {
		out = append(out, s)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// FillSeries files the recent records of one full read of path in the series and the sessions
// list, for ledgers kept before either was. Like FillProjects, only records already in the
// totals count; seen drops records already filed during this catch-up.
func (l *Ledger) FillSeries(provider, path string, res sources.Result, seen map[uint64]struct{}, now time.Time) {
	file := l.Files[path]
	project := file.Project
	if project == "" {
		project = res.Project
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
		l.addRecent(provider, project, r, ModelKey(r.Model, pricing.Bucket(r.Prompt)), now)
	}
	for _, e := range res.Events {
		if !e.At.After(file.Cursor.LastEvent) {
			l.touchSession(provider, e.Session, project, e.At, now)
		}
	}
}
