// Package pricing turns token counts into estimated USD at API list prices.
//
// Prices come from models.dev: an embedded snapshot (catalog.json, regenerated with
// scripts/update-pricing.py) and, when allowed, a daily refresh cached on disk.
package pricing

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"sort"
)

//go:embed catalog.json
var embedded []byte

// Price is USD per million tokens. Tiers apply when a request's prompt (input plus
// cache reads and writes) exceeds Context tokens.
type Price struct {
	Provider   string  `json:"provider"`
	Input      float64 `json:"input"`
	Output     float64 `json:"output"`
	CacheRead  float64 `json:"cache_read"`
	CacheWrite float64 `json:"cache_write"`
	Tiers      []Tier  `json:"tiers,omitempty"`
}

type Tier struct {
	Context    int64   `json:"context"`
	Input      float64 `json:"input"`
	Output     float64 `json:"output"`
	CacheRead  float64 `json:"cache_read"`
	CacheWrite float64 `json:"cache_write"`
}

// Catalog maps normalized model ids to prices.
type Catalog struct {
	Source    string           `json:"source"`
	Generated string           `json:"generated"`
	Models    map[string]Price `json:"models"`
}

// Usage is what one model consumed. CacheWrite5m and CacheWrite1h together are the cache writes;
// Reasoning is part of Output and is not priced separately.
type Usage struct {
	Input        int64
	Output       int64
	CacheRead    int64
	CacheWrite5m int64
	CacheWrite1h int64
	Reasoning    int64
}

// Total is every token of the usage; reasoning is already inside Output.
func (u Usage) Total() int64 {
	return u.Input + u.Output + u.CacheRead + u.CacheWrite5m + u.CacheWrite1h
}

// mostTokens is far more than one record can hold. A larger count is a damaged one; a few of them
// would overflow every sum they are part of.
const mostTokens = 1_000_000_000_000

// Plausible is false for a negative or impossibly large count.
func (u Usage) Plausible() bool {
	for _, n := range []int64{u.Input, u.Output, u.CacheRead, u.CacheWrite5m, u.CacheWrite1h, u.Reasoning} {
		if n < 0 || n > mostTokens {
			return false
		}
	}
	return true
}

// Embedded returns the catalog compiled into the binary.
func Embedded() *Catalog {
	c, err := parseCatalog(embedded)
	if err != nil {
		panic(fmt.Sprintf("pricing: embedded catalog: %v", err))
	}
	return c
}

func parseCatalog(raw []byte) (*Catalog, error) {
	var c Catalog
	if err := json.Unmarshal(raw, &c); err != nil {
		return nil, err
	}
	if len(c.Models) == 0 {
		return nil, fmt.Errorf("catalog has no models")
	}
	for id, p := range c.Models {
		sort.Slice(p.Tiers, func(i, j int) bool { return p.Tiers[i].Context < p.Tiers[j].Context })
		c.Models[id] = p
	}
	return &c, nil
}

// Lookup finds the price of a raw model name as written in a log.
func (c *Catalog) Lookup(model string) (Price, bool) {
	id := Normalize(model)
	if id == "" {
		return Price{}, false
	}
	p, ok := c.Models[id]
	return p, ok
}

// Cost prices usage of one model whose requests fell in prompt-size bucket b (see Bucket).
// ok is false when the model has no known price.
func (c *Catalog) Cost(model string, b int, u Usage) (usd float64, ok bool) {
	p, ok := c.Lookup(model)
	if !ok {
		return 0, false
	}
	in, out, read, write := p.Input, p.Output, p.CacheRead, p.CacheWrite
	for _, t := range p.Tiers {
		if b >= bucketFor(t.Context) {
			in, out, read, write = t.Input, t.Output, or(t.CacheRead, read), or(t.CacheWrite, write)
		}
	}
	if write == 0 {
		write = in * 1.25
	}
	// Anthropic bills one-hour cache writes at twice the input price.
	write1h := in * 2
	if p.Provider != "anthropic" {
		write1h = write
	}
	usd = float64(u.Input)*in + float64(u.Output)*out + float64(u.CacheRead)*read +
		float64(u.CacheWrite5m)*write + float64(u.CacheWrite1h)*write1h
	return usd / 1e6, true
}

func or(v, fallback float64) float64 {
	if v == 0 {
		return fallback
	}
	return v
}

// Bucket boundaries for prompt sizes. Every tier context size in the catalog is one of these,
// so storing the bucket per request is enough to apply tiers later with fresher prices.
var boundaries = []int64{100_000, 200_000, 272_000}

// Bucket returns how many boundaries a request's prompt size exceeds (0…3).
func Bucket(promptTokens int64) int {
	b := 0
	for _, limit := range boundaries {
		if promptTokens > limit {
			b++
		}
	}
	return b
}

// bucketFor returns the first bucket at which a tier of the given context size applies.
func bucketFor(context int64) int {
	for i, limit := range boundaries {
		if context <= limit {
			return i + 1
		}
	}
	return len(boundaries) + 1
}
