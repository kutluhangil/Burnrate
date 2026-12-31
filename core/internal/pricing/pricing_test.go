package pricing

import (
	"context"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestNormalize(t *testing.T) {
	cases := map[string]string{
		"claude-opus-5-5":                 "claude-opus-5-5",
		"claude-fable-5.2":                "claude-fable-5-2",
		"claude-haiku-4-5-20251001":       "claude-haiku-4-5",
		"claude-opus-5-5[1m]":             "claude-opus-5-5",
		"anthropic/claude-sonnet-5-5":     "claude-sonnet-5-5",
		"us.anthropic.claude-opus-5-v1:0": "claude-opus-5",
		"models/gemini-3.1-pro-preview":   "gemini-3.1-pro-preview",
		"GPT-6-Luna":                      "gpt-6-luna",
		"<synthetic>":                     "",
		"opus":                            "opus",
	}
	for in, want := range cases {
		if got := Normalize(in); got != want {
			t.Errorf("Normalize(%q) = %q, want %q", in, got, want)
		}
	}
}

func near(a, b float64) bool { return math.Abs(a-b) < 1e-9 }

func TestCostOpus(t *testing.T) {
	c := Embedded()
	// One million of each bucket at $4 in, $20 out, $0.20 read, $5 write (5 min), $8 write (1 h).
	u := Usage{Input: 1e6, Output: 1e6, CacheRead: 1e6, CacheWrite5m: 1e6, CacheWrite1h: 1e6}
	got, ok := c.Cost("claude-opus-5-5", 0, u)
	if !ok || !near(got, 4+20+0.2+5+8) {
		t.Fatalf("cost = %v, %v", got, ok)
	}
}

func TestCostTierApplies(t *testing.T) {
	c := Embedded()
	u := Usage{Input: 1e6}
	short, _ := c.Cost("claude-haiku-5-5", Bucket(90_000), u)
	long, _ := c.Cost("claude-haiku-5-5", Bucket(150_000), u)
	if !near(short, 0.1) || !near(long, 0.5) {
		t.Fatalf("haiku short %v long %v", short, long)
	}
	// gpt-6-luna's tier starts above 272K, so 250K prompts stay on the base price.
	mid, _ := c.Cost("gpt-6-luna", Bucket(250_000), u)
	top, _ := c.Cost("gpt-6-luna", Bucket(300_000), u)
	if !near(mid, 0.1) || !near(top, 0.2) {
		t.Fatalf("luna mid %v top %v", mid, top)
	}
}

func TestUnknownModelIsUnpriced(t *testing.T) {
	if _, ok := Embedded().Cost("opus", 0, Usage{Input: 10}); ok {
		t.Fatal("bare alias must stay unpriced")
	}
}

func TestEveryTierMatchesABoundary(t *testing.T) {
	for id, p := range Embedded().Models {
		for _, tier := range p.Tiers {
			found := false
			for _, b := range boundaries {
				found = found || b == tier.Context
			}
			if !found {
				t.Errorf("%s: tier at %d is not a bucket boundary; add it to boundaries", id, tier.Context)
			}
		}
	}
}

func TestLoadPrefersFreshCacheAndFallsBack(t *testing.T) {
	dir := t.TempDir()
	c, err := Load(context.Background(), dir, false)
	if err != nil || c.Models["claude-opus-5-5"].Input != 4 {
		t.Fatalf("offline with no cache should give the embedded catalog: %v", err)
	}
	custom := &Catalog{Source: "test", Models: map[string]Price{"x": {Input: 1, Output: 2}}}
	if err := writeCache(filepath.Join(dir, cacheFile), custom); err != nil {
		t.Fatal(err)
	}
	c, _ = Load(context.Background(), dir, true) // fresh cache wins, no download
	if c.Source != "test" {
		t.Fatalf("fresh cache ignored: %s", c.Source)
	}
	old := time.Now().Add(-48 * time.Hour)
	_ = os.Chtimes(filepath.Join(dir, cacheFile), old, old)
	c, _ = Load(context.Background(), dir, false) // stale cache still beats embedded when offline
	if c.Source != "test" {
		t.Fatalf("stale cache ignored offline: %s", c.Source)
	}
}

func TestACacheFromTheFutureIsNotFresh(t *testing.T) {
	for age, want := range map[time.Duration]bool{time.Minute: true, -time.Minute: true, 25 * time.Hour: false, -72 * time.Hour: false} {
		if got := isFresh(time.Now().Add(-age)); got != want {
			t.Errorf("age %v: fresh %v, want %v", age, got, want)
		}
	}
}
