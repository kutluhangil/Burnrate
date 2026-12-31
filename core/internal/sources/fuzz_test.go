package sources_test

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
	"github.com/kutluhangil/Burnrate/core/internal/sources/codex"
	"github.com/kutluhangil/Burnrate/core/internal/sources/copilot"
	"github.com/kutluhangil/Burnrate/core/internal/sources/gemini"
)

// Other programs write these logs. Whatever a file holds, reading it must neither crash nor hang.
func FuzzRead(f *testing.F) {
	for _, name := range []string{"claude/testdata/session.jsonl", "codex/testdata/rollout-2026-12-02T10-00-00-abc.jsonl"} {
		seed, err := os.ReadFile(name)
		if err != nil {
			f.Fatal(err)
		}
		f.Add(seed)
	}
	dir := f.TempDir()
	readers := []sources.Source{claude.New(dir), codex.New(dir), gemini.New(dir), copilot.New(dir)}
	f.Fuzz(func(t *testing.T, log []byte) {
		path := filepath.Join(t.TempDir(), "session-1.jsonl")
		if err := os.WriteFile(path, log, 0o600); err != nil {
			t.Fatal(err)
		}
		for _, r := range readers {
			res, _ := r.Read(path, sources.Cursor{})
			_, _ = r.Read(path, res.Cursor)
		}
	})
}
