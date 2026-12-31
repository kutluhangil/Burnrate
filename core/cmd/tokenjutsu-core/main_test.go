package main

import (
	"bytes"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// The App Store edition must not carry the code its rules forbid, so the dependency list is checked
// rather than trusted.
func TestLeavesOutTheFullAppsReaders(t *testing.T) {
	out, err := exec.Command("go", "list", "-deps", ".").Output()
	if err != nil {
		t.Skip("the go command is not available:", err)
	}
	for _, pkg := range strings.Fields(string(out)) {
		if strings.HasSuffix(pkg, "/internal/docker") || strings.HasSuffix(pkg, "/internal/statusline") {
			t.Errorf("%s is linked in", pkg)
		}
	}
}

func TestReadsTheFoldersItIsGiven(t *testing.T) {
	dir := t.TempDir()
	log := filepath.Join(dir, "opened", "projects", "-demo", "s.jsonl")
	if err := os.MkdirAll(filepath.Dir(log), 0o755); err != nil {
		t.Fatal(err)
	}
	line := `{"type":"assistant","timestamp":"2026-12-01T10:00:00Z","sessionId":"s","cwd":"/demo","requestId":"r","message":{"id":"m","model":"claude-opus-5-5","stop_reason":"end_turn","usage":{"input_tokens":10,"output_tokens":20}}}`
	if err := os.WriteFile(log, []byte(line+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("CLAUDE_CONFIG_DIR", filepath.Join(dir, "opened"))
	t.Setenv("BURNRATE_DATA_DIR", filepath.Join(dir, "data"))
	t.Setenv("BURNRATE_CACHE_DIR", filepath.Join(dir, "cache"))
	stdin, app := io.Pipe()
	timeout := time.AfterFunc(20*time.Second, func() { app.Close() })
	defer timeout.Stop()
	out := &closeOn{want: `"total":30`, pipe: app}
	var errs bytes.Buffer
	args := []string{"watch", "--exit-on-eof", "--offline", "--disable", "codex,antigravity,gemini,copilot"}
	if code := run(args, stdin, out, &errs); code != 0 {
		t.Fatalf("exit %d: %s", code, errs.String())
	}
	if !out.seen {
		t.Error("the log's usage never reached the output")
	}
}

// closeOn hangs up on the core, as the app does, once the output holds `want`.
type closeOn struct {
	want string
	pipe io.Closer
	seen bool
}

func (c *closeOn) Write(p []byte) (int, error) {
	if !c.seen && bytes.Contains(p, []byte(c.want)) {
		c.seen = true
		c.pipe.Close()
	}
	return len(p), nil
}
