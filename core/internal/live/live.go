// Package live turns log growth into session states: working (the log grew in the last
// WorkingFor), idle (open, waiting for the user) and finished turns.
package live

import (
	"sort"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

const (
	// WorkingFor is how long after the last growth a session still counts as working.
	WorkingFor = 8 * time.Second
	// IdleFor is how long a quiet session stays listed before it is dropped.
	IdleFor = 10 * time.Minute
	// turnEndSlack lets a few bookkeeping lines follow the end-of-turn marker.
	turnEndSlack = 3 * time.Second
)

type session struct {
	provider string
	project  string
	branch   string
	client   string
	started  time.Time // start of the current turn
	last     time.Time // last growth
	ended    time.Time // last finished turn
	between  bool      // a turn finished; the next real growth starts the next one
}

// Tracker follows sessions by file path.
type Tracker struct {
	sessions map[string]*session
	last     []model.Session // what Sessions returned last time, for change detection
}

func New() *Tracker { return &Tracker{sessions: map[string]*session{}} }

// Grew records that the file at path grew at now. lastEvent is the newest event time the read
// found (zero if unknown) and turnEnd the newest end-of-turn marker (zero if none). It returns
// a Done when this growth finished a turn.
func (t *Tracker) Grew(path, provider, project string, now, lastEvent, turnEnd time.Time) *model.Done {
	s := t.sessions[path]
	if s == nil {
		s = &session{provider: provider, started: now}
		t.sessions[path] = s
	}
	if s.project == "" {
		s.project = project // the project the session started in; a later `cd` does not move it
	}
	if s.between && now.Sub(s.ended) > turnEndSlack {
		s.started, s.between = now, false // first growth after a finished turn
	}
	if now.Sub(s.last) > IdleFor {
		s.started = now
	}
	s.last = now

	if turnEnd.IsZero() || (!lastEvent.IsZero() && lastEvent.Sub(turnEnd) > turnEndSlack) {
		return nil // still mid-turn: the end marker is older than the latest activity
	}
	if !s.ended.IsZero() && !turnEnd.After(s.ended) {
		return nil
	}
	s.ended = turnEnd
	d := &model.Done{Type: "done", Provider: s.provider, Project: s.project,
		DurationS: int64(max(turnEnd.Sub(s.started), 0) / time.Second)}
	s.between = true
	return d
}

// Describe records the git branch and client a read of the file at path found; empty values
// keep what was known.
func (t *Tracker) Describe(path, branch, client string) {
	s := t.sessions[path]
	if s == nil {
		return
	}
	if branch != "" {
		s.branch = branch
	}
	if client != "" {
		s.client = client
	}
}

// Sessions lists live sessions at now, working first, then by last activity.
func (t *Tracker) Sessions(now time.Time) []model.Session {
	out := []model.Session{}
	for path, s := range t.sessions {
		quiet := now.Sub(s.last)
		if quiet > IdleFor {
			delete(t.sessions, path)
			continue
		}
		state := model.StateIdle
		if quiet <= WorkingFor && (s.ended.IsZero() || s.last.Sub(s.ended) > turnEndSlack) {
			state = model.StateWorking
		}
		out = append(out, model.Session{Provider: s.provider, Project: s.project, State: state,
			StartedAt: s.started, LastEventAt: s.last, Branch: s.branch, Client: s.client})
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].State != out[j].State {
			return out[i].State == model.StateWorking
		}
		if !out[i].LastEventAt.Equal(out[j].LastEventAt) {
			return out[i].LastEventAt.After(out[j].LastEventAt)
		}
		return out[i].Project < out[j].Project
	})
	return out
}

// Changed reports whether the session list differs from the last call that returned true,
// ignoring last-event times so steady work does not flood the stream.
func (t *Tracker) Changed(now time.Time) ([]model.Session, bool) {
	cur := t.Sessions(now)
	same := len(cur) == len(t.last)
	for i := 0; same && i < len(cur); i++ {
		a, b := cur[i], t.last[i]
		same = a.Provider == b.Provider && a.Project == b.Project && a.State == b.State && a.StartedAt.Equal(b.StartedAt) &&
			a.Branch == b.Branch && a.Client == b.Client
	}
	if same {
		return cur, false
	}
	t.last = cur
	return cur, true
}

// Working reports whether any session is working.
func (t *Tracker) Working(now time.Time) bool {
	for _, s := range t.Sessions(now) {
		if s.State == model.StateWorking {
			return true
		}
	}
	return false
}
