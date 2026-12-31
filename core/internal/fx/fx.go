// Package fx keeps US dollar exchange rates for showing costs in other currencies. Rates come
// from frankfurter.dev (European Central Bank reference rates, no key), at most once a day,
// cached on disk. Costs stay in USD everywhere else; the apps multiply when they display.
package fx

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"time"
)

// Symbols are the currencies offered besides USD.
var Symbols = []string{"EUR", "TRY"}

// URL is the rates endpoint; a variable so tests can point it at a local server.
var URL = "https://api.frankfurter.dev/v1/latest?base=USD&symbols=EUR,TRY"

const (
	cacheFile = "fx.json"
	maxAge    = 24 * time.Hour
	maxBody   = 1 << 16
)

// Rates are units of each currency per US dollar on Date (YYYY-MM-DD).
type Rates struct {
	Date  string             `json:"date"`
	Rates map[string]float64 `json:"rates"`
}

// Load returns the cache if it is under a day old, otherwise a download when online is true,
// otherwise the cache of any age. With no cache and no download it returns nil: the apps then
// fall back to a rate typed in by hand, or to USD.
func Load(ctx context.Context, cacheDir string, online bool) (*Rates, error) {
	path := filepath.Join(cacheDir, cacheFile)
	cached, _ := read(path)
	if cached != nil {
		if info, err := os.Stat(path); err == nil && isFresh(info.ModTime()) {
			return cached, nil
		}
	}
	if !online {
		return cached, nil
	}
	fresh, err := download(ctx)
	if err != nil {
		return cached, fmt.Errorf("exchange rate refresh failed: %w", err)
	}
	_ = write(path, fresh)
	return fresh, nil
}

// isFresh is false for a time still to come too: a clock once set ahead must not stop the refresh.
func isFresh(written time.Time) bool {
	age := time.Since(written)
	return age >= -time.Hour && age < maxAge
}

func download(ctx context.Context) (*Rates, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, URL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "burnrate-core")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	raw, err := io.ReadAll(io.LimitReader(resp.Body, maxBody))
	if err != nil {
		return nil, err
	}
	return parse(raw)
}

func parse(raw []byte) (*Rates, error) {
	var r Rates
	if err := json.Unmarshal(raw, &r); err != nil {
		return nil, err
	}
	for _, s := range Symbols {
		if v := r.Rates[s]; !(v > 0) {
			return nil, errors.New("missing rate for " + s)
		}
	}
	if r.Date == "" {
		return nil, errors.New("missing date")
	}
	return &r, nil
}

func read(path string) (*Rates, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return parse(raw)
}

func write(path string, r *Rates) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	raw, err := json.Marshal(r)
	if err != nil {
		return err
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}
