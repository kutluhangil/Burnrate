// Package codex reads Codex rollout logs ($CODEX_HOME/sessions and archived_sessions,
// plain .jsonl or zstd-compressed .jsonl.zst).
package codex

import (
	"bytes"
	"encoding/json"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/klauspost/compress/zstd"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Source struct {
	roots []string
}

// New reads the given rollout directories.
func New(roots ...string) *Source { return &Source{roots: roots} }

// Default honours CODEX_HOME and otherwise reads ~/.codex.
func Default() *Source {
	home := os.Getenv("CODEX_HOME")
	if home == "" {
		h, err := os.UserHomeDir()
		if err != nil {
			return New()
		}
		home = filepath.Join(h, ".codex")
	}
	return New(filepath.Join(home, "sessions"), filepath.Join(home, "archived_sessions"))
}

func (s *Source) ID() string { return model.Codex }

func (s *Source) Files() ([]string, error) {
	var files []string
	for _, root := range s.roots {
		err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				if path == root {
					return fs.SkipDir
				}
				return nil
			}
			name := d.Name()
			if !d.IsDir() && strings.HasPrefix(name, "rollout-") &&
				(strings.HasSuffix(name, ".jsonl") || strings.HasSuffix(name, ".jsonl.zst")) {
				files = append(files, path)
			}
			return nil
		})
		if err != nil {
			return files, err
		}
	}
	return files, nil
}

type tokens struct {
	Input      int64 `json:"input_tokens"`
	Cached     int64 `json:"cached_input_tokens"`
	CacheWrite int64 `json:"cache_write_input_tokens"`
	Output     int64 `json:"output_tokens"`
	Reasoning  int64 `json:"reasoning_output_tokens"`
	Total      int64 `json:"total_tokens"`
}

type line struct {
	Timestamp string `json:"timestamp"`
	Type      string `json:"type"`
	Payload   struct {
		Type  string `json:"type"`
		ID    string `json:"id"`
		Model string `json:"model"`
		Cwd   string `json:"cwd"`
		// "subagent" for a thread another one started, "user" otherwise.
		ThreadSource string `json:"thread_source"`
		Info         *struct {
			Total *tokens `json:"total_token_usage"`
			Last  *tokens `json:"last_token_usage"`
		} `json:"info"`
	} `json:"payload"`
}

// state is what a mid-file read needs from earlier lines.
type state struct {
	Session  string `json:"s,omitempty"`
	Model    string `json:"m,omitempty"`
	Total    int64  `json:"t,omitempty"` // last cumulative total, to skip repeated token_count events
	HasTotal bool   `json:"ht,omitempty"`
	Agent    bool   `json:"a,omitempty"`
}

var (
	markMeta    = []byte(`"session_meta"`)
	markContext = []byte(`"turn_context"`)
	markCount   = []byte(`"token_count"`)
	markDone    = []byte(`"task_complete"`)
	tsPrefix    = []byte(`{"timestamp":"`)
)

func (s *Source) Read(path string, from sources.Cursor) (sources.Result, error) {
	f, err := os.Open(path)
	if err != nil {
		return sources.Result{Cursor: from}, err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return sources.Result{Cursor: from}, err
	}

	var r io.Reader = f
	start := from.Offset
	st := state{}
	compressed := strings.HasSuffix(path, ".zst")
	if compressed || info.Size() < start {
		start = 0 // compressed files cannot be resumed; record keys drop what was counted before
	} else if from.State != "" {
		_ = json.Unmarshal([]byte(from.State), &st)
	}
	if compressed {
		dec, err := zstd.NewReader(f, zstd.WithDecoderConcurrency(1))
		if err != nil {
			return sources.Result{Cursor: from}, err
		}
		defer dec.Close()
		r = dec
	} else if _, err := f.Seek(start, io.SeekStart); err != nil {
		return sources.Result{Cursor: from}, err
	}

	var res sources.Result
	offset, err := sources.EachLine(r, start, func(raw []byte) {
		if !bytes.Contains(raw, markMeta) && !bytes.Contains(raw, markContext) &&
			!bytes.Contains(raw, markCount) && !bytes.Contains(raw, markDone) {
			if at, ok := quickTimestamp(raw); ok {
				res.Events = append(res.Events, sources.Event{At: at, Session: st.Session})
			}
			return
		}
		var l line
		if json.Unmarshal(raw, &l) != nil {
			res.Skipped++
			return
		}
		at, err := time.Parse(time.RFC3339Nano, l.Timestamp)
		if err != nil {
			res.Skipped++
			return
		}
		p := l.Payload
		switch {
		case l.Type == "session_meta":
			if p.ID != "" {
				st.Session = p.ID
			}
			st.Agent = st.Agent || p.ThreadSource == "subagent"
			if p.Cwd != "" {
				res.Project = sources.Project(p.Cwd)
			}
			return // opening Codex is not work: a session never prompted adds no active time or session
		case l.Type == "turn_context":
			if p.Model != "" {
				st.Model = p.Model
			}
			if p.Cwd != "" && res.Project == "" {
				res.Project = sources.Project(p.Cwd)
			}
		case l.Type == "event_msg" && p.Type == "task_complete":
			res.TurnEnd = at
		case p.Type == "token_count" && p.Info != nil && p.Info.Last != nil:
			if rec, ok := record(&st, at, p.Info.Last, p.Info.Total); ok {
				res.Records = append(res.Records, rec)
			}
		}
		res.Events = append(res.Events, sources.Event{At: at, Session: st.Session})
	})
	if compressed {
		offset = info.Size()
	}
	res.Agent = st.Agent
	stateJSON, _ := json.Marshal(st)
	size, mod := info.Size(), info.ModTime()
	if err != nil {
		size, mod = -1, time.Time{}
	}
	res.Cursor = sources.Cursor{Size: size, ModTime: mod, Offset: offset,
		LastEvent: from.LastEvent, State: string(stateJSON)}
	return res, err
}

// record turns one token_count event into a billed request. Codex repeats the event without
// new usage (e.g. on rate-limit updates); those keep the same cumulative total and are skipped.
func record(st *state, at time.Time, last, total *tokens) (sources.Record, bool) {
	if total != nil {
		if st.HasTotal && total.Total == st.Total {
			return sources.Record{}, false
		}
		st.Total = total.Total
		st.HasTotal = true
	}
	if last.Input == 0 && last.Output == 0 {
		return sources.Record{}, false
	}
	m := st.Model
	if m == "" {
		m = "codex-unknown" // no turn_context yet: counted, but left unpriced rather than guessed
	}
	cum := strconv.FormatInt(st.Total, 10)
	if total == nil {
		cum = at.Format(time.RFC3339Nano)
	}
	cached := min(max(last.Cached, 0), max(last.Input, 0))
	write := min(max(last.CacheWrite, 0), max(last.Input, 0)-cached)
	return sources.Record{
		Key:     sources.Key(model.Codex, st.Session, cum, strconv.FormatInt(last.Total, 10)),
		At:      at,
		Session: st.Session,
		Model:   m,
		Usage: pricing.Usage{
			Input:        max(last.Input, 0) - cached - write, // OpenAI counts cached input inside input
			Output:       max(last.Output, 0),                 // reasoning is already inside output
			CacheRead:    cached,
			CacheWrite5m: write,
			Reasoning:    max(last.Reasoning, 0),
		},
		Prompt: max(last.Input, 0),
	}, true
}

// quickTimestamp reads the leading timestamp of a rollout line without decoding the rest.
func quickTimestamp(raw []byte) (time.Time, bool) {
	if !bytes.HasPrefix(raw, tsPrefix) {
		return time.Time{}, false
	}
	rest := raw[len(tsPrefix):]
	end := bytes.IndexByte(rest, '"')
	if end < 0 {
		return time.Time{}, false
	}
	t, err := time.Parse(time.RFC3339Nano, string(rest[:end]))
	return t, err == nil
}
