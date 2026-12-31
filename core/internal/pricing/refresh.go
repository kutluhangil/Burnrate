package pricing

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"time"
)

// URL is the price list; a variable so tests can point it at a local server.
var URL = "https://models.dev/api.json"

const (
	cacheFile = "pricing.json"
	maxAge    = 24 * time.Hour
	maxBody   = 64 << 20
)

var firstParty = []string{"anthropic", "openai", "google"}

// Load returns the freshest catalog available: the disk cache if it is under a day old,
// otherwise a models.dev download when online is true, otherwise the cache of any age,
// otherwise the embedded snapshot. It never fails; errors only explain a fallback.
func Load(ctx context.Context, cacheDir string, online bool) (*Catalog, error) {
	path := filepath.Join(cacheDir, cacheFile)
	cached, cachedErr := readCache(path)
	if cached != nil && cachedErr == nil {
		if info, err := os.Stat(path); err == nil && isFresh(info.ModTime()) {
			return cached, nil
		}
	}
	if online {
		fresh, err := download(ctx)
		if err == nil {
			_ = writeCache(path, fresh)
			return fresh, nil
		}
		if cached != nil {
			return cached, fmt.Errorf("models.dev refresh failed, using cached prices: %w", err)
		}
		return Embedded(), fmt.Errorf("models.dev refresh failed, using built-in prices: %w", err)
	}
	if cached != nil {
		return cached, nil
	}
	return Embedded(), nil
}

func readCache(path string) (*Catalog, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return parseCatalog(raw)
}

func writeCache(path string, c *Catalog) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	raw, err := json.Marshal(c)
	if err != nil {
		return err
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

// isFresh is false for a time still to come too: a clock once set ahead must not stop the refresh.
func isFresh(written time.Time) bool {
	age := time.Since(written)
	return age >= -time.Hour && age < maxAge
}

func download(ctx context.Context) (*Catalog, error) {
	ctx, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, URL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "burnrate")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("models.dev: HTTP %d", resp.StatusCode)
	}
	raw, err := io.ReadAll(io.LimitReader(resp.Body, maxBody))
	if err != nil {
		return nil, err
	}
	return fromModelsDev(raw)
}

type modelsDevCost struct {
	Input      *float64 `json:"input"`
	Output     *float64 `json:"output"`
	CacheRead  float64  `json:"cache_read"`
	CacheWrite float64  `json:"cache_write"`
	Tiers      []struct {
		Input      float64 `json:"input"`
		Output     float64 `json:"output"`
		CacheRead  float64 `json:"cache_read"`
		CacheWrite float64 `json:"cache_write"`
		Tier       struct {
			Type string `json:"type"`
			Size int64  `json:"size"`
		} `json:"tier"`
	} `json:"tiers"`
}

// fromModelsDev keeps the same subset as scripts/update-pricing.py.
func fromModelsDev(raw []byte) (*Catalog, error) {
	var all map[string]struct {
		Models map[string]struct {
			Cost *modelsDevCost `json:"cost"`
		} `json:"models"`
	}
	if err := json.Unmarshal(raw, &all); err != nil {
		return nil, err
	}
	c := &Catalog{Source: "models.dev", Generated: time.Now().Format(time.DateOnly), Models: map[string]Price{}}
	for _, provider := range firstParty {
		for id, m := range all[provider].Models {
			if m.Cost == nil || m.Cost.Input == nil || m.Cost.Output == nil {
				continue
			}
			if _, taken := c.Models[id]; taken {
				continue
			}
			p := Price{Provider: provider, Input: *m.Cost.Input, Output: *m.Cost.Output,
				CacheRead: m.Cost.CacheRead, CacheWrite: m.Cost.CacheWrite}
			for _, t := range m.Cost.Tiers {
				if t.Tier.Type == "context" {
					p.Tiers = append(p.Tiers, Tier{Context: t.Tier.Size, Input: t.Input, Output: t.Output,
						CacheRead: t.CacheRead, CacheWrite: t.CacheWrite})
				}
			}
			c.Models[id] = p
		}
	}
	raw, err := json.Marshal(c)
	if err != nil {
		return nil, err
	}
	return parseCatalog(raw)
}
