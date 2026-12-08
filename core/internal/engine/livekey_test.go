package engine

import (
	"testing"

	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/antigravity"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
)

func TestLiveKeyJoinsAntigravitySubAgents(t *testing.T) {
	read := sources.Result{Events: []sources.Event{{Session: "parent"}}}
	a := &fileState{src: antigravity.New()}
	b := &fileState{src: antigravity.New()}
	if liveKey(a, "a.db", sources.Result{}) != "a.db" {
		t.Error("before any read the path is the key")
	}
	ka, kb := liveKey(a, "a.db", read), liveKey(b, "b.db", read)
	if ka != kb || ka != model.Antigravity+"/parent" {
		t.Errorf("sub-agents %q and %q should share their parent's key", ka, kb)
	}
	if liveKey(a, "a.db", sources.Result{}) != ka {
		t.Error("a throttled growth keeps the key the last read found")
	}
	c := &fileState{src: claude.New()}
	if liveKey(c, "c.jsonl", read) != "c.jsonl" {
		t.Error("Claude Code files stay keyed by path")
	}
}
