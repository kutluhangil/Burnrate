package claude

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

func copyFixture(t *testing.T) (dir, path string) {
	t.Helper()
	raw, err := os.ReadFile("testdata/session.jsonl")
	if err != nil {
		t.Fatal(err)
	}
	dir = t.TempDir()
	path = filepath.Join(dir, "-Users-x-Projects-Demo", "s1.jsonl")
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	return dir, path
}

func TestReadParsesUsageAndEvents(t *testing.T) {
	dir, path := copyFixture(t)
	s := New(dir, filepath.Join(dir, "missing"))
	files, err := s.Files()
	if err != nil || len(files) != 1 {
		t.Fatalf("files = %v, %v", files, err)
	}
	res, err := s.Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Project != "Demo" {
		t.Errorf("project = %q", res.Project)
	}
	if len(res.Records) != 3 {
		t.Fatalf("records = %d, want 3 (incomplete and synthetic skipped)", len(res.Records))
	}
	first, dup, fable := res.Records[0], res.Records[1], res.Records[2]
	if first.Key == 0 || first.Key != dup.Key {
		t.Errorf("duplicate copies must share a key: %d %d", first.Key, dup.Key)
	}
	want := pricing.Usage{Input: 10, Output: 200, CacheRead: 5000, CacheWrite5m: 1000, CacheWrite1h: 2000, Reasoning: 50}
	if first.Usage != want || first.Prompt != 8010 || first.Model != "claude-opus-5-5" || first.Session != "s1" {
		t.Errorf("first = %+v", first)
	}
	if fable.Usage.CacheWrite5m != 10 || fable.Usage.CacheWrite1h != 0 {
		t.Errorf("without cache_creation all writes are 5-minute writes: %+v", fable.Usage)
	}
	if len(res.Events) != 7 {
		t.Errorf("events = %d, want 7", len(res.Events))
	}
	if want := "2026-12-02T10:03:00Z"; res.TurnEnd.UTC().Format("2006-01-02T15:04:05Z") != want {
		t.Errorf("turn end = %v, want %s", res.TurnEnd, want)
	}
	if res.Skipped != 1 {
		t.Errorf("skipped = %d, want 1", res.Skipped)
	}
	info, _ := os.Stat(path)
	if res.Cursor.Offset >= info.Size() || res.Cursor.Size != info.Size() {
		t.Errorf("the trailing partial line must not be consumed: offset %d size %d", res.Cursor.Offset, info.Size())
	}
}

func TestSubAgentFilesAreMarked(t *testing.T) {
	dir, path := copyFixture(t)
	s := New(dir)
	if res, _ := s.Read(path, sources.Cursor{}); res.Agent {
		t.Error("a session is no sub-agent")
	}
	child := filepath.Join(filepath.Dir(path), "agent-a1b2.jsonl")
	if err := os.Rename(path, child); err != nil {
		t.Fatal(err)
	}
	if res, _ := s.Read(child, sources.Cursor{}); !res.Agent {
		t.Error("agent-*.jsonl is a sub-agent's log")
	}
}

func TestReadIsIncremental(t *testing.T) {
	dir, path := copyFixture(t)
	s := New(dir)
	first, err := s.Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	again, _ := s.Read(path, first.Cursor)
	if len(again.Events) != 0 || len(again.Records) != 0 {
		t.Fatalf("nothing new expected, got %d events", len(again.Events))
	}
	f, _ := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0)
	_, _ = f.WriteString(`tent":"done"}}` + "\n")
	_ = f.Close()
	next, _ := s.Read(path, again.Cursor)
	if len(next.Events) != 1 || next.Skipped != 0 {
		t.Fatalf("completed line: events %d skipped %d", len(next.Events), next.Skipped)
	}
}

func TestReadAfterTruncationStartsOver(t *testing.T) {
	dir, path := copyFixture(t)
	s := New(dir)
	res, _ := s.Read(path, sources.Cursor{Offset: 1 << 40})
	if len(res.Records) != 3 {
		t.Fatalf("records = %d", len(res.Records))
	}
}

func TestStreamingIntermediateChunkDoesNotLockOutFinalRecord(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "-Users-x-Projects-Demo", "stream.jsonl")
	_ = os.MkdirAll(filepath.Dir(path), 0o755)
	content := `{"type":"assistant","timestamp":"2026-12-02T10:00:00Z","sessionId":"s1","requestId":"req_s","message":{"id":"msg_s","model":"claude-opus-5-5","stop_reason":null,"usage":{"input_tokens":5,"output_tokens":3,"cache_read_input_tokens":5000}}}` + "\n" +
		`{"type":"assistant","timestamp":"2026-12-02T10:00:05Z","sessionId":"s1","requestId":"req_s","message":{"id":"msg_s","model":"claude-opus-5-5","stop_reason":"end_turn","usage":{"input_tokens":5,"output_tokens":420,"cache_read_input_tokens":5000}}}` + "\n"
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	res, err := New(dir).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 1 || res.Records[0].Usage.Output != 420 {
		t.Fatalf("records = %+v, want 1 record with output=420", res.Records)
	}
	if len(res.Events) != 2 {
		t.Fatalf("events = %d, want 2 (streaming chunk still counts for activity)", len(res.Events))
	}
}
