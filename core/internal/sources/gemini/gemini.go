// Package gemini reads Gemini CLI chat recordings (~/.gemini/tmp/<project>/chats/session-*.jsonl,
// or session-*.json from older releases). Format: gemini-cli packages/core/src/services/
// chatRecordingTypes.ts.
package gemini

import (
	"bytes"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

type Source struct {
	roots []string
}

// New reads the given Gemini CLI tmp directories.
func New(roots ...string) *Source { return &Source{roots: roots} }

// Default reads ~/.gemini/tmp.
func Default() *Source {
	dir := paths.GeminiDir()
	if dir == "" {
		return New()
	}
	return New(filepath.Join(dir, "tmp"))
}

func (s *Source) ID() string { return model.Gemini }

func (s *Source) Files() ([]string, error) {
	var files []string
	for _, root := range s.roots {
		for _, ext := range []string{"jsonl", "json"} {
			m, err := filepath.Glob(filepath.Join(root, "*", "chats", "session-*."+ext))
			if err != nil {
				return files, err
			}
			files = append(files, m...)
		}
	}
	return files, nil
}

type tokens struct {
	Input    int64 `json:"input"`  // promptTokenCount, cached included
	Output   int64 `json:"output"` // candidatesTokenCount
	Cached   int64 `json:"cached"`
	Thoughts int64 `json:"thoughts"`
	Tool     int64 `json:"tool"` // toolUsePromptTokenCount
}

type message struct {
	ID        string  `json:"id"`
	Timestamp string  `json:"timestamp"`
	Type      string  `json:"type"`
	Model     string  `json:"model"`
	Tokens    *tokens `json:"tokens"`
}

type conversation struct {
	SessionID string    `json:"sessionId"`
	Messages  []message `json:"messages"`
}

var (
	markTimestamp = []byte(`"timestamp"`)
	markSession   = []byte(`"sessionId"`)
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
	res := sources.Result{Project: filepath.Base(filepath.Dir(filepath.Dir(path)))}
	session := strings.TrimSuffix(strings.TrimSuffix(filepath.Base(path), ".jsonl"), ".json")
	cursor := sources.Cursor{Size: info.Size(), ModTime: info.ModTime(), LastEvent: from.LastEvent}

	if strings.HasSuffix(path, ".json") { // legacy: one JSON document, read whole
		var c conversation
		if err := json.NewDecoder(f).Decode(&c); err != nil {
			res.Skipped++
			res.Cursor = cursor
			return res, nil
		}
		if c.SessionID != "" {
			session = c.SessionID
		}
		for _, m := range c.Messages {
			add(&res, session, m)
		}
		cursor.Offset = info.Size()
		res.Cursor = cursor
		return res, nil
	}

	start := from.Offset
	if info.Size() < start { // rewritten in place: read again, keys drop repeats
		start = 0
	} else if from.State != "" {
		session = from.State
	}
	if _, err := f.Seek(start, io.SeekStart); err != nil {
		return sources.Result{Cursor: from}, err
	}
	offset, err := sources.EachLine(f, start, func(raw []byte) {
		if bytes.Contains(raw, markSession) && !bytes.Contains(raw, markTimestamp) {
			var meta struct {
				SessionID string `json:"sessionId"`
			}
			if json.Unmarshal(raw, &meta) == nil && meta.SessionID != "" {
				session = meta.SessionID
			}
			return
		}
		if !bytes.Contains(raw, markTimestamp) {
			return // $set and other non-message lines
		}
		var m message
		if json.Unmarshal(raw, &m) != nil {
			res.Skipped++
			return
		}
		add(&res, session, m)
	})
	cursor.Offset, cursor.State = offset, session
	if err != nil {
		cursor.Size, cursor.ModTime = -1, time.Time{}
	}
	res.Cursor = cursor
	return res, err
}

func add(res *sources.Result, session string, m message) {
	if m.Timestamp == "" {
		return
	}
	at, err := time.Parse(time.RFC3339Nano, m.Timestamp)
	if err != nil {
		res.Skipped++
		return
	}
	res.Events = append(res.Events, sources.Event{At: at, Session: session})
	t := m.Tokens
	if m.Type != "gemini" || t == nil || t.Input+t.Output+t.Thoughts+t.Tool == 0 {
		return
	}
	name := m.Model
	if name == "" {
		name = "gemini-unknown"
	}
	prompt := max(t.Input, 0)
	cached := min(max(t.Cached, 0), prompt)
	keyID := m.ID
	if keyID == "" {
		keyID = m.Timestamp + "|" + name + "|" + strconv.FormatInt(t.Input, 10) + "|" +
			strconv.FormatInt(t.Output, 10) + "|" + strconv.FormatInt(t.Thoughts, 10)
	}
	res.Records = append(res.Records, sources.Record{
		Key:     sources.Key(model.Gemini, session, keyID),
		At:      at,
		Session: session,
		Model:   name,
		Usage: pricing.Usage{
			Input:     prompt - cached + max(t.Tool, 0), // tool-use prompt tokens bill as input
			Output:    max(t.Output, 0) + max(t.Thoughts, 0),
			CacheRead: cached,
			Reasoning: max(t.Thoughts, 0),
		},
		Prompt: prompt + max(t.Tool, 0),
	})
}
