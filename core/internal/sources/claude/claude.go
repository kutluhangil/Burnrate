// Package claude reads Claude Code session logs (~/.claude/projects/**/*.jsonl).
package claude

import (
	"bytes"
	"encoding/json"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Source struct {
	roots []string
}

// New reads the given projects directories.
func New(roots ...string) *Source { return &Source{roots: roots} }

// Default honours CLAUDE_CONFIG_DIR (comma-separated) and otherwise reads ~/.claude and
// ~/.config/claude, like Claude Code itself.
func Default() *Source {
	var dirs []string
	if env := os.Getenv("CLAUDE_CONFIG_DIR"); env != "" {
		for _, d := range strings.Split(env, ",") {
			if d = strings.TrimSpace(d); d != "" {
				dirs = append(dirs, d)
			}
		}
	} else if home, err := os.UserHomeDir(); err == nil {
		dirs = []string{filepath.Join(home, ".claude"), filepath.Join(home, ".config", "claude")}
	}
	roots := make([]string, 0, len(dirs))
	for _, d := range dirs {
		roots = append(roots, filepath.Join(d, "projects"))
	}
	return New(roots...)
}

func (s *Source) ID() string { return model.Claude }

func (s *Source) Files() ([]string, error) {
	var files []string
	for _, root := range s.roots {
		err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				if path == root {
					return fs.SkipDir // root missing: nothing to read
				}
				return nil
			}
			if !d.IsDir() && strings.HasSuffix(d.Name(), ".jsonl") {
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

type usage struct {
	Input         int64 `json:"input_tokens"`
	Output        int64 `json:"output_tokens"`
	CacheRead     int64 `json:"cache_read_input_tokens"`
	CacheCreate   int64 `json:"cache_creation_input_tokens"`
	CacheCreation *struct {
		OneHour int64 `json:"ephemeral_1h_input_tokens"`
	} `json:"cache_creation"`
	OutputDetails *struct {
		Thinking int64 `json:"thinking_tokens"`
	} `json:"output_tokens_details"`
}

type line struct {
	Type      string `json:"type"`
	Timestamp string `json:"timestamp"`
	SessionID string `json:"sessionId"`
	Cwd       string `json:"cwd"`
	GitBranch string `json:"gitBranch"`
	Client    string `json:"entrypoint"`
	RequestID string `json:"requestId"`
	Sidechain bool   `json:"isSidechain"`
	Message   *struct {
		ID         string  `json:"id"`
		Model      string  `json:"model"`
		StopReason *string `json:"stop_reason"`
		Usage      *usage  `json:"usage"`
	} `json:"message"`
}

var (
	markAssistant = []byte(`"type":"assistant"`)
	markUser      = []byte(`"type":"user"`)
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
	start := from.Offset
	if info.Size() < start { // rewritten or truncated: read again, keys drop repeats
		start = 0
	}
	if _, err := f.Seek(start, 0); err != nil {
		return sources.Result{Cursor: from}, err
	}

	// Sub-agents write agent-<id>.jsonl files of their own.
	res := sources.Result{Agent: strings.HasPrefix(filepath.Base(path), "agent-")}
	offset, err := sources.EachLine(f, start, func(raw []byte) {
		if !bytes.Contains(raw, markAssistant) && !bytes.Contains(raw, markUser) {
			return
		}
		var l line
		if json.Unmarshal(raw, &l) != nil {
			res.Skipped++
			return
		}
		if l.Type != "assistant" && l.Type != "user" {
			return
		}
		at, err := time.Parse(time.RFC3339Nano, l.Timestamp)
		if err != nil {
			res.Skipped++
			return
		}
		if res.Project == "" && l.Cwd != "" {
			res.Project = sources.Project(l.Cwd)
		}
		if l.GitBranch != "" && l.GitBranch != "HEAD" {
			res.Branch = l.GitBranch
		}
		if l.Client != "" {
			res.Client = l.Client
		}
		res.Events = append(res.Events, sources.Event{At: at, Session: l.SessionID})
		if l.Type == "assistant" && l.Message != nil && l.Message.StopReason != nil && *l.Message.StopReason == "end_turn" {
			res.TurnEnd = at
		}
		if rec, ok := record(l, at, raw); ok {
			res.Records = append(res.Records, rec)
		}
	})
	size, mod := info.Size(), info.ModTime()
	if err != nil {
		size, mod = -1, time.Time{}
	}
	res.Cursor = sources.Cursor{Size: size, ModTime: mod, Offset: offset, LastEvent: from.LastEvent}
	return res, err
}

func record(l line, at time.Time, raw []byte) (sources.Record, bool) {
	m := l.Message
	if l.Type != "assistant" || m == nil || m.Usage == nil || pricing.Normalize(m.Model) == "" {
		return sources.Record{}, false
	}
	u := m.Usage
	// A streamed record that has not finished yet: counted when its completed copy arrives.
	if m.StopReason == nil {
		return sources.Record{}, false
	}
	oneHour := int64(0)
	if u.CacheCreation != nil {
		oneHour = min(max(u.CacheCreation.OneHour, 0), max(u.CacheCreate, 0))
	}
	reasoning := int64(0)
	if u.OutputDetails != nil {
		reasoning = u.OutputDetails.Thinking
	}
	key := uint64(0)
	if m.ID != "" || l.RequestID != "" {
		key = sources.Key(model.Claude, m.ID, l.RequestID)
	} else {
		key = sources.Key(model.Claude, string(raw))
	}
	return sources.Record{
		Key:     key,
		At:      at,
		Session: l.SessionID,
		Model:   m.Model,
		Usage: pricing.Usage{
			Input:        max(u.Input, 0),
			Output:       max(u.Output, 0),
			CacheRead:    max(u.CacheRead, 0),
			CacheWrite5m: max(u.CacheCreate, 0) - oneHour,
			CacheWrite1h: oneHour,
			Reasoning:    max(reasoning, 0),
		},
		Prompt: max(u.Input, 0) + max(u.CacheRead, 0) + max(u.CacheCreate, 0),
		Agent:  l.Sidechain,
	}, true
}
