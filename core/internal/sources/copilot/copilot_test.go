package copilot

import (
	"os"
	"path/filepath"
	"sort"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

const fixtures = "../../../testdata/quotadeck/copilot"

func session(t *testing.T, root, id string, fixture ...string) string {
	t.Helper()
	dir := filepath.Join(root, id)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	var data []byte
	for _, f := range fixture {
		b, err := os.ReadFile(filepath.Join(fixtures, f))
		if err != nil {
			t.Fatal(err)
		}
		data = append(data, b...)
	}
	path := filepath.Join(dir, "events.jsonl")
	if err := os.WriteFile(path, data, 0o644); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestReadsShutdownPerModel(t *testing.T) {
	root := t.TempDir()
	path := session(t, root, "sess-1", "session_start.jsonl", "synthetic_multi_model.jsonl")
	session(t, root, "sess-2", "shutdown_no_usage.jsonl")
	s := New(root)
	files, err := s.Files()
	if err != nil || len(files) != 2 {
		t.Fatalf("files %v %v", files, err)
	}
	res, err := s.Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Project != "project" || res.Skipped != 0 {
		t.Errorf("project %q skipped %d", res.Project, res.Skipped)
	}
	if len(res.Events) != 0 {
		t.Errorf("start and shutdown counted as work: %d events", len(res.Events))
	}
	sort.Slice(res.Records, func(i, j int) bool { return res.Records[i].Model < res.Records[j].Model })
	if len(res.Records) != 2 {
		t.Fatalf("records %d, want 2", len(res.Records))
	}
	haiku, mini := res.Records[0], res.Records[1]
	if haiku.Model != "claude-haiku-4.5" || haiku.Session != "sess-1" {
		t.Errorf("haiku %+v", haiku)
	}
	if want := (pricing.Usage{Input: 9, Output: 499, CacheWrite5m: 6119, Reasoning: 364}); haiku.Usage != want {
		t.Errorf("haiku usage %+v, want %+v", haiku.Usage, want)
	}
	if want := (pricing.Usage{Input: 5505, Output: 167, CacheRead: 3840, Reasoning: 105}); mini.Usage != want {
		t.Errorf("mini usage %+v, want %+v", mini.Usage, want)
	}
	if !haiku.At.Equal(time.Date(2026, 7, 8, 12, 56, 53, 554e6, time.UTC)) || haiku.Key == mini.Key {
		t.Errorf("at %v keys %d %d", haiku.At, haiku.Key, mini.Key)
	}
}

func TestSkipsNoiseAndReadsActivity(t *testing.T) {
	root := t.TempDir()
	path := session(t, root, "s", "synthetic_noise.jsonl")
	res, err := New(root).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 1 || res.Records[0].Model != "gpt-5.4-mini" {
		t.Fatalf("records %+v", res.Records)
	}
	if res.TurnEnd.IsZero() || len(res.Events) == 0 {
		t.Errorf("turn end %v, events %d", res.TurnEnd, len(res.Events))
	}
}

func TestResumesAtOffset(t *testing.T) {
	root := t.TempDir()
	path := session(t, root, "s", "session_start.jsonl")
	s := New(root)
	first, err := s.Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	more, _ := os.ReadFile(filepath.Join(fixtures, "shutdown_premium_whole_request.jsonl"))
	f, _ := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0)
	_, _ = f.Write(more)
	_ = f.Close()
	next, err := s.Read(path, first.Cursor)
	if err != nil || len(next.Records) != 1 || next.Records[0].Usage.Input != 48373 {
		t.Fatalf("records %+v %v", next.Records, err)
	}
	if next.Records[0].Prompt != 48373 {
		t.Errorf("prompt %d", next.Records[0].Prompt)
	}
}
