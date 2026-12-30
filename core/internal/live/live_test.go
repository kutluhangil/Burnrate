package live

import (
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/model"
)

var t0 = time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC)

func sec(n int) time.Time { return t0.Add(time.Duration(n) * time.Second) }

func TestWorkingThenIdleThenGone(t *testing.T) {
	tr := New()
	if d := tr.Grew("a", "claude", "Demo", sec(0), sec(0), time.Time{}); d != nil {
		t.Fatal("no turn end yet")
	}
	s, changed := tr.Changed(sec(1))
	if !changed || len(s.Sessions) != 1 || s.Sessions[0].State != model.StateWorking || s.Sessions[0].Project != "Demo" {
		t.Fatalf("sessions = %+v", s)
	}
	if _, changed := tr.Changed(sec(2)); changed {
		t.Fatal("nothing changed")
	}
	if s := tr.Sessions(sec(20)); s[0].State != model.StateIdle {
		t.Fatalf("quiet 20 s should be idle: %+v", s)
	}
	if s := tr.Sessions(sec(0).Add(IdleFor + time.Second)); len(s) != 0 {
		t.Fatalf("expired sessions must be dropped: %+v", s)
	}
}

func TestTurnEndEmitsDoneOnce(t *testing.T) {
	tr := New()
	tr.Grew("a", "codex", "Demo", sec(0), sec(0), time.Time{})
	tr.Grew("a", "codex", "Demo", sec(30), sec(30), time.Time{})
	d := tr.Grew("a", "codex", "Demo", sec(65), sec(65), sec(65))
	if d == nil || d.DurationS != 65 || d.Provider != "codex" || d.Project != "Demo" {
		t.Fatalf("done = %+v", d)
	}
	if tr.Sessions(sec(66))[0].State != model.StateIdle {
		t.Fatal("finished turn is idle immediately")
	}
	if d := tr.Grew("a", "codex", "Demo", sec(66), sec(66), sec(65)); d != nil {
		t.Fatal("same marker must not fire twice")
	}
	// A new turn starts on the next growth and is timed from there.
	tr.Grew("a", "codex", "Demo", sec(100), sec(100), sec(65))
	if tr.Sessions(sec(101))[0].State != model.StateWorking {
		t.Fatal("new turn should be working")
	}
	d = tr.Grew("a", "codex", "Demo", sec(110), sec(110), sec(110))
	if d == nil || d.DurationS != 10 {
		t.Fatalf("second done = %+v", d)
	}
}

func TestOldMarkerDuringNewWorkIsIgnored(t *testing.T) {
	tr := New()
	if d := tr.Grew("a", "claude", "", sec(50), sec(50), sec(10)); d != nil {
		t.Fatal("an end marker older than the latest activity is not a finished turn")
	}
}

func TestDescribeKeepsBranchAndClient(t *testing.T) {
	tr := New()
	now := time.Now()
	tr.Grew("a.jsonl", "claude", "Burnrate", now, time.Time{}, time.Time{})
	tr.Describe("a.jsonl", "main", "cli")
	tr.Describe("a.jsonl", "", "")
	tr.Describe("missing.jsonl", "x", "y")
	got := tr.Sessions(now)
	if len(got) != 1 || got[0].Branch != "main" || got[0].Client != "cli" {
		t.Fatalf("sessions = %+v", got)
	}
	if _, changed := tr.Changed(now); !changed {
		t.Fatal("first Changed should report a change")
	}
	tr.Describe("a.jsonl", "feature", "")
	if _, changed := tr.Changed(now); !changed {
		t.Fatal("a new branch should count as a change")
	}
	tr.Runs("a.jsonl", "claude-opus-5-5", 20)
	tr.Runs("missing.jsonl", "x", 1)
	if got, changed := tr.Changed(now); !changed || got.Sessions[0].Model != "claude-opus-5-5" || got.Sessions[0].OutputPrice != 20 {
		t.Fatalf("a new model should count as a change: %+v", got.Sessions)
	}
}

func TestSessionKeepsItsFirstProject(t *testing.T) {
	tr := New()
	tr.Grew("a", "claude", "~", sec(0), sec(0), time.Time{})
	tr.Grew("a", "claude", "-Users-me", sec(1), sec(1), time.Time{})
	if s := tr.Sessions(sec(2)); s[0].Project != "~" {
		t.Fatalf("project = %q, want ~", s[0].Project)
	}
}

func TestSubAgentsAreCountedWhileTheyWork(t *testing.T) {
	tr := New()
	tr.Agent("a", "claude", sec(0), false)
	tr.Agent("b", "claude", sec(5), false)
	tr.Agent("c", "codex", sec(5), false)
	if a, changed := tr.Changed(sec(6)); !changed || a.Agents["claude"] != 2 || a.Agents["codex"] != 1 {
		t.Fatalf("agents = %+v", a.Agents)
	}
	if _, changed := tr.Changed(sec(7)); changed {
		t.Fatal("nothing changed")
	}
	tr.Agent("b", "claude", sec(8), true)
	if a, changed := tr.Changed(sec(9)); !changed || a.Agents["claude"] != 1 {
		t.Fatalf("a finished agent still counts: %+v", a.Agents)
	}
	if a, _ := tr.Changed(sec(6).Add(AgentFor)); a.Agents != nil {
		t.Fatalf("quiet agents still count: %+v", a.Agents)
	}
}
