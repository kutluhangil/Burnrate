package engine

import (
	"bufio"
	"context"
	"encoding/json"
	"io"
	"math"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/fx"
	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
)

func serve(t *testing.T, h http.HandlerFunc) {
	t.Helper()
	srv := httptest.NewServer(h)
	prices, rates := pricing.URL, fx.URL
	pricing.URL, fx.URL = srv.URL, srv.URL
	t.Cleanup(func() {
		pricing.URL, fx.URL = prices, rates
		srv.CloseClientConnections()
		srv.Close()
	})
}

func TestASilentNetworkHoldsNothingUp(t *testing.T) {
	quit := make(chan struct{})
	serve(t, func(_ http.ResponseWriter, r *http.Request) {
		select { // answers nobody, like a captive portal that drops packets
		case <-quit:
		case <-r.Context().Done():
		}
	})
	defer close(quit)
	dir := t.TempDir()
	logs := filepath.Join(dir, "projects", "-x-Demo")
	_ = os.MkdirAll(logs, 0o755)
	_ = os.WriteFile(filepath.Join(logs, "s.jsonl"), []byte(line(time.Now(), "end_turn")), 0o644)

	began := time.Now()
	e, errs := Open(Options{LedgerPath: filepath.Join(dir, "ledger.gob"), CacheDir: filepath.Join(dir, "cache"),
		Online: true, Rates: true, Sources: []sources.Source{claude.New(filepath.Join(dir, "projects"))}})
	if len(errs) > 0 {
		t.Fatal(errs)
	}
	pr, pw := io.Pipe()
	ctx, cancel := context.WithCancel(context.Background())
	stopped := make(chan struct{})
	go func() { _ = e.Watch(ctx, pw); pw.Close(); close(stopped) }()
	sc := bufio.NewScanner(pr)
	sc.Buffer(nil, 1<<22)
	for sc.Scan() && !strings.Contains(sc.Text(), `"state":"ready"`) {
	}
	if took := time.Since(began); took > 3*time.Second {
		t.Fatalf("the numbers took %v with a network that does not answer", took)
	}
	cancel()
	go func() { _, _ = io.Copy(io.Discard, pr) }()
	select {
	case <-stopped:
	case <-time.After(3 * time.Second):
		t.Fatal("the watch must end while a download hangs")
	}
}

func TestAFailedRefreshKeepsThePrices(t *testing.T) {
	serve(t, func(w http.ResponseWriter, _ *http.Request) { http.Error(w, "down", http.StatusInternalServerError) })
	e, _ := Open(Options{LedgerPath: filepath.Join(t.TempDir(), "l"), CacheDir: t.TempDir(), Online: true, Rates: true})
	prices, rates := e.Refresh(context.Background())
	if prices == nil || rates == nil {
		t.Fatalf("errors %v, %v; want both", prices, rates)
	}
	if e.outputPrice("claude-opus-5-5") == 0 {
		t.Fatal("the built-in prices are gone")
	}
}

func TestAnEventThatIsNoJSONDoesNotEndTheWatch(t *testing.T) {
	var out strings.Builder
	w := &watcher{out: &out, errors: map[string]string{}}
	if err := w.emit(map[string]float64{"cost": math.Inf(1)}); err != nil {
		t.Fatal(err)
	}
	var got struct{ Type, Source string }
	if err := json.Unmarshal([]byte(out.String()), &got); err != nil || got.Type != "error" || got.Source != "event" {
		t.Fatalf("%q", out.String())
	}
}

// A folder that cannot be read for a while looks empty. Its cursors go, and reading it again from
// the start must not count anything twice.
func TestAFolderThatComesBackIsNotCountedTwice(t *testing.T) {
	dir := t.TempDir()
	root := filepath.Join(dir, "projects")
	logs := filepath.Join(root, "-x-Demo")
	_ = os.MkdirAll(logs, 0o755)
	_ = os.WriteFile(filepath.Join(logs, "s.jsonl"), []byte(line(time.Now(), "tool_use")+line(time.Now().Add(time.Second), "end_turn")), 0o644)
	e, _ := Open(Options{LedgerPath: filepath.Join(dir, "ledger.gob"), CacheDir: dir, Sources: []sources.Source{claude.New(root)}})
	total := func() int64 {
		if err := e.ScanAll(); err != nil {
			t.Fatal(err)
		}
		return e.Snapshot().Periods["all"].Tokens.Total
	}
	before := total()
	_ = os.Rename(root, root+"-away")
	if away := total(); away != before {
		t.Fatalf("total %d while the folder is away, want %d", away, before)
	}
	_ = os.Rename(root+"-away", root)
	if back := total(); before != 60 || back != before {
		t.Fatalf("total %d, then %d; want 60 twice", before, back)
	}
}
