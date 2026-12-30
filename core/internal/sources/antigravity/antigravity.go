// Package antigravity reads Google Antigravity conversation stores
// (~/.gemini/antigravity{,-cli,-ide}/conversations/*.db, SQLite with protobuf rows).
package antigravity

import (
	"database/sql"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"

	_ "modernc.org/sqlite" // pure-Go SQLite driver

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Source struct {
	roots []string
}

// New reads the conversations directories given.
func New(roots ...string) *Source { return &Source{roots: roots} }

// Default reads the app, CLI and IDE stores under ~/.gemini.
func Default() *Source {
	dir := paths.GeminiDir()
	if dir == "" {
		return New()
	}
	var roots []string
	for _, d := range []string{"antigravity", "antigravity-cli", "antigravity-ide"} {
		roots = append(roots, filepath.Join(dir, d, "conversations"))
	}
	return New(roots...)
}

func (s *Source) ID() string { return model.Antigravity }

func (s *Source) Files() ([]string, error) {
	var files []string
	for _, root := range s.roots {
		matches, err := filepath.Glob(filepath.Join(root, "*.db"))
		if err != nil {
			return files, err
		}
		files = append(files, matches...)
	}
	return files, nil
}

// Stat folds the write-ahead log into the database's size and time: a running conversation
// writes to the -wal file long before the database file itself changes.
func (s *Source) Stat(path string) (int64, time.Time, error) {
	info, err := os.Stat(path)
	if err != nil {
		return 0, time.Time{}, err
	}
	size, mod := info.Size(), info.ModTime()
	if wal, err := os.Stat(path + "-wal"); err == nil {
		size += wal.Size()
		if wal.ModTime().After(mod) {
			mod = wal.ModTime()
		}
	}
	return size, mod, nil
}

// Read always reads the whole store; record keys drop rows counted before.
func (s *Source) Read(path string, from sources.Cursor) (sources.Result, error) {
	size, mod, err := s.Stat(path)
	if err != nil {
		return sources.Result{Cursor: from}, err
	}
	st, err := readStore(path)
	if err != nil {
		return sources.Result{Cursor: from}, err
	}
	rows, steps := st.rows, st.steps
	conversation := strings.TrimSuffix(filepath.Base(path), ".db")
	// A sub-agent runs in a conversation store of its own; its session is the conversation that
	// started it, as a Claude Code sub-agent belongs to its parent session.
	session := conversation
	if st.root != "" {
		session = st.root
	}
	res := sources.Result{Agent: session != conversation}
	if st.workspace != "" {
		res.Project = sources.Project(strings.TrimRight(st.workspace, "/"))
	}
	for _, ts := range steps { // every step (prompt, tool call, reply) is activity
		res.Events = append(res.Events, sources.Event{At: time.Unix(ts.sec, ts.nanos).UTC(), Session: session})
	}
	lastModel := ""
	for _, r := range rows {
		t, ok := parseTurn(r.data)
		if ok && t.seconds == 0 {
			ts, found := steps[t.stepUUID]
			t.seconds, t.nanos, ok = ts.sec, ts.nanos, found
		}
		if !ok {
			res.Skipped++
			continue
		}
		at := time.Unix(t.seconds, t.nanos).UTC()
		res.Events = append(res.Events, sources.Event{At: at, Session: session})
		if t.model != "" {
			lastModel = t.model
		}
		if !t.hasUsage || t.input+t.cacheRead+t.output+t.reasoning == 0 {
			continue
		}
		id := t.responseID
		if id == "" {
			id = "row:" + strconv.FormatInt(r.idx, 10)
		}
		m := lastModel
		if m == "" {
			m = "antigravity-unknown"
		}
		res.Records = append(res.Records, sources.Record{
			Key:     sources.Key(model.Antigravity, conversation, id),
			At:      at,
			Session: session,
			Model:   PriceModel(m),
			Usage: pricing.Usage{
				Input:     t.input,
				Output:    t.output + t.reasoning, // Gemini bills thinking as output
				CacheRead: t.cacheRead,
				Reasoning: t.reasoning,
			},
			Prompt: t.input + t.cacheRead,
		})
	}
	sort.Slice(res.Events, func(i, j int) bool {
		if !res.Events[i].At.Equal(res.Events[j].At) {
			return res.Events[i].At.Before(res.Events[j].At)
		}
		return res.Events[i].Session < res.Events[j].Session
	})
	res.Cursor = sources.Cursor{Size: size, ModTime: mod, LastEvent: from.LastEvent}
	return res, nil
}

type row struct {
	idx  int64
	data []byte
}

type stamp struct{ sec, nanos int64 }

type store struct {
	rows      []row
	steps     map[string]stamp
	root      string // conversation that started this one; "" if unknown
	workspace string // folder the conversation worked in; "" if unknown
}

// readStore opens the store read-only. A live store is read with its write-ahead log; if that
// is not possible without writing (no shared-memory file), the database file alone is read.
func readStore(path string) (store, error) {
	st, err := query(path, "mode=ro&_pragma=query_only(1)&_pragma=busy_timeout(2000)")
	if err != nil {
		st, err = query(path, "immutable=1")
	}
	return st, err
}

// fileURI builds the SQLite URI for a path. Windows paths become file:///C:/dir/x.db: SQLite
// reads anything after file:// as an authority, and backslashes are not separators in a URI.
func fileURI(path, params string) string {
	p := filepath.ToSlash(path)
	if len(p) >= 2 && p[1] == ':' {
		p = "/" + p
	}
	u := url.URL{Scheme: "file", Path: p, RawQuery: params}
	return u.String()
}

func query(path, params string) (store, error) {
	db, err := sql.Open("sqlite", fileURI(path, params))
	if err != nil {
		return store{}, err
	}
	defer db.Close()
	db.SetMaxOpenConns(1)

	st := store{steps: map[string]stamp{}}
	err = each(db, `SELECT idx, data FROM gen_metadata WHERE typeof(data) = 'blob' ORDER BY idx`, func(idx int64, b []byte) {
		st.rows = append(st.rows, row{idx: idx, data: b})
	})
	if err != nil {
		return store{}, fmt.Errorf("antigravity: %s: %w", filepath.Base(path), err)
	}
	// Older stores have no steps table; their turns carry their own time.
	_ = each(db, `SELECT idx, metadata FROM steps WHERE typeof(metadata) = 'blob'`, func(_ int64, b []byte) {
		if id, sec, nanos := parseStep(b); id != "" && sec > 0 {
			st.steps[id] = stamp{sec, nanos}
		}
	})
	// Older stores have no trajectory table either; they count as conversations of their own.
	_ = each(db, `SELECT 0, data FROM trajectory_metadata_blob WHERE id = 'main' AND typeof(data) = 'blob'`, func(_ int64, b []byte) {
		st.root, st.workspace = parseTrajectory(b)
	})
	return st, nil
}

func each(db *sql.DB, q string, fn func(idx int64, b []byte)) error {
	res, err := db.Query(q)
	if err != nil {
		return err
	}
	defer res.Close()
	for res.Next() {
		var idx int64
		var b []byte
		if err := res.Scan(&idx, &b); err != nil {
			return err
		}
		fn(idx, b)
	}
	return res.Err()
}
