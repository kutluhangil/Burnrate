package engine

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/quota"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
)

func line(ts time.Time, stop string) string {
	stopJSON := "null"
	if stop != "" {
		stopJSON = `"` + stop + `"`
	}
	return fmt.Sprintf(`{"type":"assistant","timestamp":%q,"sessionId":"s","cwd":"/x/Demo","requestId":"r%d","message":{"id":"m%d","model":"claude-opus-5-5","stop_reason":%s,"usage":{"input_tokens":10,"output_tokens":20}}}`+"\n",
		ts.UTC().Format(time.RFC3339Nano), ts.UnixNano(), ts.UnixNano(), stopJSON)
}

func TestWatchStreamsActivityAndDone(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a few seconds")
	}
	dir := t.TempDir()
	logDir := filepath.Join(dir, "projects", "-x-Demo")
	_ = os.MkdirAll(logDir, 0o755)
	logPath := filepath.Join(logDir, "s.jsonl")
	_ = os.WriteFile(logPath, []byte(line(time.Now().Add(-2*time.Minute), "end_turn")), 0o644)

	e, errs := Open(Options{
		LedgerPath: filepath.Join(dir, "ledger.gob"),
		CacheDir:   filepath.Join(dir, "cache"),
		Sources:    []sources.Source{claude.New(filepath.Join(dir, "projects"))},
	})
	if len(errs) > 0 {
		t.Fatal(errs)
	}
	pr, pw := io.Pipe()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	stopped := make(chan struct{})
	go func() { _ = e.Watch(ctx, pw); pw.Close(); close(stopped) }()

	events := make(chan map[string]any, 64)
	go func() {
		sc := bufio.NewScanner(pr)
		sc.Buffer(nil, 1<<22)
		for sc.Scan() {
			var m map[string]any
			_ = json.Unmarshal(sc.Bytes(), &m)
			events <- m
		}
		close(events)
	}()
	waitFor := func(match func(map[string]any) bool, what string) map[string]any {
		t.Helper()
		deadline := time.After(15 * time.Second)
		for {
			select {
			case m, ok := <-events:
				if !ok {
					t.Fatalf("stream ended before %s", what)
				}
				if match(m) {
					return m
				}
			case <-deadline:
				t.Fatalf("no %s", what)
			}
		}
	}
	waitFor(func(m map[string]any) bool {
		s, _ := m["scan"].(map[string]any)
		return m["type"] == "snapshot" && s["state"] == "ready"
	}, "ready snapshot")

	appendLine := func(s string) {
		f, _ := os.OpenFile(logPath, os.O_APPEND|os.O_WRONLY, 0)
		_, _ = f.WriteString(s)
		f.Close()
	}
	appendLine(line(time.Now(), "tool_use"))
	act := waitFor(func(m map[string]any) bool { return m["type"] == "activity" }, "activity")
	sessions, _ := act["sessions"].([]any)
	if len(sessions) != 1 || sessions[0].(map[string]any)["state"] != "working" || sessions[0].(map[string]any)["project"] != "Demo" {
		t.Fatalf("activity = %v", act)
	}
	if s := sessions[0].(map[string]any); s["model"] != "claude-opus-5-5" || s["output_price"] != 20.0 || act["agents"] != nil {
		t.Fatalf("activity = %v", act)
	}
	time.Sleep(1100 * time.Millisecond)
	appendLine(line(time.Now(), "end_turn"))
	done := waitFor(func(m map[string]any) bool { return m["type"] == "done" }, "done")
	if done["provider"] != "claude" || done["project"] != "Demo" {
		t.Fatalf("done = %v", done)
	}
	snap := waitFor(func(m map[string]any) bool { return m["type"] == "snapshot" }, "updated snapshot")
	today := snap["periods"].(map[string]any)["today"].(map[string]any)
	if today["tokens"].(map[string]any)["total"].(float64) != 90 { // three requests of 10 in + 20 out
		t.Fatalf("today tokens = %v", today["tokens"])
	}
	cancel()
	go func() {
		for range events { // drain so Watch can finish writing
		}
	}()
	<-stopped
	if _, err := os.Stat(filepath.Join(dir, "ledger.gob")); err != nil {
		t.Fatal("ledger must be saved on exit")
	}
}

func TestMergeLastQuotasNeverEmitsNilWindows(t *testing.T) {
	last := map[string]quota.Provider{}
	first := quota.Report{
		Type: "quota",
		Providers: []quota.Provider{
			{ID: "claude", State: quota.StateOK, Plan: "max", Windows: []quota.Window{{ID: "session", UsedPercent: 25}}},
			{ID: "codex", State: quota.StateMissing, Windows: nil},
		},
	}
	if limited := mergeLastQuotas(&first, last); limited {
		t.Fatal("should not report limited")
	}
	raw, err := json.Marshal(first)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(raw), `"windows":null`) {
		t.Fatalf("emitted null windows: %s", raw)
	}

	second := quota.Report{
		Type: "quota",
		Providers: []quota.Provider{
			{ID: "claude", State: quota.StateLimited, Windows: []quota.Window{}},
		},
	}
	if limited := mergeLastQuotas(&second, last); !limited {
		t.Fatal("expected limited=true")
	}
	if second.Providers[0].Plan != "max" || len(second.Providers[0].Windows) != 1 {
		t.Fatalf("did not preserve prior plan/windows: %+v", second.Providers[0])
	}
}
