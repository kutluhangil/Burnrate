package gemini

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/pricing"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources"
)

func TestReadRecordings(t *testing.T) {
	s := New("testdata", filepath.Join("testdata", "missing"))
	files, err := s.Files()
	if err != nil || len(files) != 2 {
		t.Fatalf("files = %v %v", files, err)
	}
	var jsonl, legacy string
	for _, f := range files {
		if strings.HasSuffix(f, ".jsonl") {
			jsonl = f
		} else {
			legacy = f
		}
	}

	res, err := s.Read(jsonl, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Project != "proj-a" || len(res.Events) != 4 || res.Skipped != 0 {
		t.Fatalf("project %q events %d skipped %d", res.Project, len(res.Events), res.Skipped)
	}
	if len(res.Records) != 2 || res.Records[0].Key != res.Records[1].Key {
		t.Fatalf("repeated message lines must share a key: %+v", res.Records)
	}
	want := pricing.Usage{Input: 2010, Output: 140, CacheRead: 3000, Reasoning: 40}
	r := res.Records[0]
	if r.Usage != want || r.Prompt != 5010 || r.Session != "gs-1" || r.Model != "gemini-3.8-flash" {
		t.Errorf("record = %+v", r)
	}
	again, _ := s.Read(jsonl, res.Cursor)
	if len(again.Events) != 0 {
		t.Errorf("nothing new expected, got %d events", len(again.Events))
	}

	old, err := s.Read(legacy, sources.Cursor{})
	if err != nil || len(old.Records) != 1 || old.Records[0].Session != "gs-old" || old.Records[0].Usage.Output != 25 {
		t.Fatalf("legacy = %+v %v", old.Records, err)
	}
}

func TestPatchLinesAndMissingIDDoNotSkipOrCollide(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "session-test.jsonl")
	content := `{"type":"$set","patch":{"text":"contains timestamp keyword"}}` + "\n" +
		`{"timestamp":"2026-12-02T10:00:00Z","type":"gemini","model":"gemini-3.8-flash","tokens":{"input":10,"output":5}}` + "\n" +
		`{"timestamp":"2026-12-02T10:01:00Z","type":"gemini","model":"gemini-3.8-flash","tokens":{"input":20,"output":8}}` + "\n"
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	res, err := New(dir).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if res.Skipped != 0 {
		t.Fatalf("skipped = %d, want 0", res.Skipped)
	}
	if len(res.Records) != 2 || res.Records[0].Key == res.Records[1].Key {
		t.Fatalf("expected 2 distinct keys when id is empty: %+v", res.Records)
	}
}
