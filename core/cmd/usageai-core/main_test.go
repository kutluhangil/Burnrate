package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
)

// isolate points every source and store at an empty temp home, so tests never read real logs.
func isolate(t *testing.T) string {
	t.Helper()
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("USERPROFILE", home) // os.UserHomeDir on Windows
	t.Setenv("USAGEAI_DATA_DIR", filepath.Join(home, "data"))
	t.Setenv("USAGEAI_CACHE_DIR", filepath.Join(home, "cache"))
	t.Setenv("CLAUDE_CONFIG_DIR", filepath.Join(home, ".claude"))
	t.Setenv("CODEX_HOME", filepath.Join(home, ".codex"))
	return home
}

func TestJSONPrintsASnapshot(t *testing.T) {
	isolate(t)
	var out, errOut bytes.Buffer
	if code := run([]string{"json", "--offline"}, nil, &out, &errOut); code != 0 {
		t.Fatalf("exit %d: %s", code, errOut.String())
	}
	var s model.Snapshot
	if err := json.Unmarshal(out.Bytes(), &s); err != nil {
		t.Fatal(err)
	}
	if s.V != model.Version || s.Coverage.Sources["claude"] != model.SourceMissing {
		t.Fatalf("snapshot = %+v", s.Coverage)
	}
}

func TestDisableMarksSource(t *testing.T) {
	isolate(t)
	var out, errOut bytes.Buffer
	run([]string{"json", "--offline", "--disable", "codex, gemini"}, nil, &out, &errOut)
	var s model.Snapshot
	_ = json.Unmarshal(out.Bytes(), &s)
	if s.Coverage.Sources["codex"] != model.SourceDisabled || s.Coverage.Sources["gemini"] != model.SourceDisabled {
		t.Fatalf("sources = %v", s.Coverage.Sources)
	}
}

func TestSummaryCountsAClaudeLog(t *testing.T) {
	home := isolate(t)
	raw, err := os.ReadFile("../../internal/sources/claude/testdata/session.jsonl")
	if err != nil {
		t.Fatal(err)
	}
	dir := filepath.Join(home, ".claude", "projects", "-x-Demo")
	_ = os.MkdirAll(dir, 0o755)
	_ = os.WriteFile(filepath.Join(dir, "s1.jsonl"), raw, 0o644)
	var out, errOut bytes.Buffer
	if code := run([]string{"summary", "--offline", "--days", "7"}, nil, &out, &errOut); code != 0 {
		t.Fatalf("exit %d: %s", code, errOut.String())
	}
	for _, want := range []string{"All", "claude", "Last 7d", "claude-opus-5-5"} {
		if !strings.Contains(out.String(), want) {
			t.Errorf("summary lacks %q:\n%s", want, out.String())
		}
	}
}

func TestWatchStopsOnEOF(t *testing.T) {
	isolate(t)
	var out, errOut bytes.Buffer
	done := make(chan int, 1)
	go func() {
		done <- run([]string{"watch", "--offline", "--exit-on-eof"}, strings.NewReader(""), &out, &errOut)
	}()
	select {
	case code := <-done:
		if code != 0 {
			t.Fatalf("exit %d: %s", code, errOut.String())
		}
	case <-time.After(10 * time.Second):
		t.Fatal("watch did not stop on EOF")
	}
	lines := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(lines) < 2 || !strings.Contains(lines[0], `"scanning"`) || !strings.Contains(lines[len(lines)-1], `"ready"`) {
		t.Fatalf("stream = %q", out.String())
	}
}

func TestUnknownCommandShowsUsage(t *testing.T) {
	var out, errOut bytes.Buffer
	if code := run([]string{"nope"}, nil, &out, &errOut); code != 2 {
		t.Fatalf("exit %d", code)
	}
	if !bytes.Contains(errOut.Bytes(), []byte("usage:")) {
		t.Fatalf("stderr = %q", errOut.String())
	}
}

func TestQuotaOfflineAndDisable(t *testing.T) {
	isolate(t)
	var out, errOut bytes.Buffer
	if code := run([]string{"quota", "--offline"}, nil, &out, &errOut); code != 0 {
		t.Fatalf("quota --offline exit %d: %s", code, errOut.String())
	}
	if !strings.Contains(out.String(), `"providers": []`) {
		t.Fatalf("expected empty providers offline: %s", out.String())
	}
	out.Reset()
	if code := run([]string{"quota", "--disable", "claude,codex,antigravity"}, nil, &out, &errOut); code != 0 {
		t.Fatalf("quota --disable exit %d: %s", code, errOut.String())
	}
	if !strings.Contains(out.String(), `"providers": []`) {
		t.Fatalf("expected all providers filtered: %s", out.String())
	}
}
