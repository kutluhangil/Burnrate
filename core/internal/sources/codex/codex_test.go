package codex

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/klauspost/compress/zstd"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

const fixture = "testdata/rollout-2026-12-02T10-00-00-abc.jsonl"

func setup(t *testing.T) (root string, plain string, raw []byte) {
	t.Helper()
	raw, err := os.ReadFile(fixture)
	if err != nil {
		t.Fatal(err)
	}
	root = t.TempDir()
	dir := filepath.Join(root, "2026", "12", "02")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	plain = filepath.Join(dir, filepath.Base(fixture))
	if err := os.WriteFile(plain, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	_ = os.WriteFile(filepath.Join(dir, "notes.txt"), []byte("x"), 0o644)
	return root, plain, raw
}

func TestReadPlainRollout(t *testing.T) {
	root, plain, _ := setup(t)
	s := New(root, filepath.Join(root, "missing"))
	files, err := s.Files()
	if err != nil || len(files) != 1 {
		t.Fatalf("files = %v %v", files, err)
	}
	res, err := s.Read(plain, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 2 {
		t.Fatalf("records = %d, want 2 (repeat and null info skipped)", len(res.Records))
	}
	first, second := res.Records[0], res.Records[1]
	want := pricing.Usage{Input: 400, Output: 50, CacheRead: 600, Reasoning: 20}
	if first.Usage != want || first.Prompt != 1000 || first.Model != "gpt-6-luna" || first.Session != "sess-1" {
		t.Errorf("first = %+v", first)
	}
	if second.Usage.Input != 100 || second.Usage.CacheRead != 1900 || second.Key == first.Key {
		t.Errorf("second = %+v", second)
	}
	if res.TurnEnd.UTC().Format("15:04:05") != "10:01:05" {
		t.Errorf("turn end = %v", res.TurnEnd)
	}
	if res.Project != "Demo" || len(res.Events) != 7 || res.Skipped != 0 {
		t.Errorf("project %q events %d skipped %d", res.Project, len(res.Events), res.Skipped)
	}
}

func TestUnpromptedSessionIsNotActivity(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "rollout-2026-12-08T12-03-08-idle.jsonl")
	meta := `{"timestamp":"2026-12-08T09:03:08.000Z","type":"session_meta","payload":{"id":"idle","cwd":"/x/Demo"}}` + "\n"
	if err := os.WriteFile(path, []byte(meta), 0o644); err != nil {
		t.Fatal(err)
	}
	res, err := New(root).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Events) != 0 || len(res.Records) != 0 || res.Project != "Demo" {
		t.Errorf("events %d records %d project %q", len(res.Events), len(res.Records), res.Project)
	}
}

func TestSubAgentThreadIsKnownAcrossReads(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "rollout-2026-12-08T12-03-08-child.jsonl")
	meta := `{"timestamp":"2026-12-08T09:03:08.000Z","type":"session_meta","payload":{"id":"child","cwd":"/x/Demo","thread_source":"subagent"}}` + "\n"
	if err := os.WriteFile(path, []byte(meta), 0o644); err != nil {
		t.Fatal(err)
	}
	s := New(root)
	first, _ := s.Read(path, sources.Cursor{})
	if next, _ := s.Read(path, first.Cursor); !first.Agent || !next.Agent {
		t.Errorf("agent = %v, then %v", first.Agent, next.Agent)
	}
	_ = os.WriteFile(path, []byte(strings.Replace(meta, "subagent", "user", 1)), 0o644)
	if res, _ := s.Read(path, sources.Cursor{}); res.Agent {
		t.Error("a thread the user started is no sub-agent")
	}
}

func TestResumeKeepsSessionAndModel(t *testing.T) {
	root, plain, raw := setup(t)
	s := New(root)
	cut := 0
	for i, n := 0, 0; i < len(raw); i++ { // keep the first three lines
		if raw[i] == '\n' {
			if n++; n == 3 {
				cut = i + 1
				break
			}
		}
	}
	_ = os.WriteFile(plain, raw[:cut], 0o644)
	first, _ := s.Read(plain, sources.Cursor{})
	if len(first.Records) != 0 {
		t.Fatalf("no usage in the first three lines, got %d", len(first.Records))
	}
	_ = os.WriteFile(plain, raw, 0o644)
	next, _ := s.Read(plain, first.Cursor)
	if len(next.Records) != 2 || next.Records[0].Model != "gpt-6-luna" || next.Records[0].Session != "sess-1" {
		t.Fatalf("resumed records = %+v", next.Records)
	}
}

func TestCompressedRolloutMatchesPlain(t *testing.T) {
	root, plain, raw := setup(t)
	enc, _ := zstd.NewWriter(nil)
	zpath := plain + ".zst"
	if err := os.WriteFile(zpath, enc.EncodeAll(raw, nil), 0o644); err != nil {
		t.Fatal(err)
	}
	s := New(root)
	p, _ := s.Read(plain, sources.Cursor{})
	z, err := s.Read(zpath, sources.Cursor{Offset: 99})
	if err != nil {
		t.Fatal(err)
	}
	if len(z.Records) != len(p.Records) || z.Records[0].Key != p.Records[0].Key {
		t.Fatalf("compressed copy must yield the same keys: %d vs %d", len(z.Records), len(p.Records))
	}
	info, _ := os.Stat(zpath)
	if z.Cursor.Offset != info.Size() {
		t.Errorf("offset = %d, want file size", z.Cursor.Offset)
	}
}

func TestTaskCompleteWithKeywordAndZeroTotalFirstEvent(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "rollout-edge.jsonl")
	content := `{"timestamp":"2026-12-02T10:00:00Z","type":"event_msg","payload":{"type":"user_message","message":"mentioned task_complete in text"}}` + "\n" +
		`{"timestamp":"2026-12-02T10:00:10Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":0},"last_token_usage":{"input_tokens":12,"output_tokens":3}}}}` + "\n" +
		`{"timestamp":"2026-12-02T10:00:20Z","type":"event_msg","payload":{"type":"task_complete","model":"session_meta"}}` + "\n"
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	res, err := New(dir).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 1 || res.Records[0].Usage.Input != 12 {
		t.Fatalf("records = %+v", res.Records)
	}
	if res.TurnEnd.UTC().Format("15:04:05") != "10:00:20" {
		t.Fatalf("turnEnd = %v, want 10:00:20", res.TurnEnd)
	}
}
