package fx

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

const body = `{"amount":1.0,"base":"USD","date":"2026-12-03","rates":{"EUR":0.92362,"TRY":50.883}}`

func serve(t *testing.T, status int, text string) *int {
	hits := new(int)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		*hits++
		w.WriteHeader(status)
		_, _ = w.Write([]byte(text))
	}))
	t.Cleanup(srv.Close)
	old := URL
	URL = srv.URL
	t.Cleanup(func() { URL = old })
	return hits
}

func TestDownloadThenCache(t *testing.T) {
	hits := serve(t, 200, body)
	dir := t.TempDir()
	r, err := Load(context.Background(), dir, true)
	if err != nil || r.Rates["TRY"] != 50.883 || r.Date != "2026-12-03" {
		t.Fatalf("%+v %v", r, err)
	}
	if _, err := Load(context.Background(), dir, true); err != nil || *hits != 1 {
		t.Fatalf("fresh cache must be reused, hits=%d err=%v", *hits, err)
	}
}

func TestStaleCacheWhenDownloadFails(t *testing.T) {
	serve(t, 500, "")
	dir := t.TempDir()
	path := filepath.Join(dir, cacheFile)
	if err := os.WriteFile(path, []byte(body), 0o644); err != nil {
		t.Fatal(err)
	}
	old := time.Now().Add(-48 * time.Hour)
	_ = os.Chtimes(path, old, old)
	r, err := Load(context.Background(), dir, true)
	if r == nil || r.Rates["EUR"] != 0.92362 || err == nil {
		t.Fatalf("want stale cache plus an error, got %+v %v", r, err)
	}
}

func TestOfflineWithoutCache(t *testing.T) {
	hits := serve(t, 200, body)
	r, err := Load(context.Background(), t.TempDir(), false)
	if r != nil || err != nil || *hits != 0 {
		t.Fatalf("offline must not download: %+v %v hits=%d", r, err, *hits)
	}
}

func TestRejectsIncompleteRates(t *testing.T) {
	if _, err := parse([]byte(`{"date":"2026-12-03","rates":{"EUR":0.9}}`)); err == nil {
		t.Fatal("a missing TRY rate must be rejected")
	}
}
