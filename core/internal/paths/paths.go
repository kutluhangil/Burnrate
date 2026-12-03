// Package paths says where usageai-core keeps its ledger and caches.
package paths

import (
	"os"
	"path/filepath"
	"runtime"
)

// DataDir holds the ledger. USAGEAI_DATA_DIR overrides it (tests, portable setups).
// macOS: ~/Library/Application Support/UsageAI-Bar; Windows: %LOCALAPPDATA%\UsageAI-Bar;
// Linux: $XDG_DATA_HOME/usageai-bar.
func DataDir() string {
	if d := os.Getenv("USAGEAI_DATA_DIR"); d != "" {
		return d
	}
	home, _ := os.UserHomeDir()
	switch runtime.GOOS {
	case "darwin":
		return filepath.Join(home, "Library", "Application Support", "UsageAI-Bar")
	case "windows":
		if local := os.Getenv("LOCALAPPDATA"); local != "" {
			return filepath.Join(local, "UsageAI-Bar")
		}
		return filepath.Join(home, "AppData", "Local", "UsageAI-Bar")
	}
	if x := os.Getenv("XDG_DATA_HOME"); x != "" {
		return filepath.Join(x, "usageai-bar")
	}
	return filepath.Join(home, ".local", "share", "usageai-bar")
}

// CacheDir holds the downloaded price catalog. USAGEAI_CACHE_DIR overrides it.
func CacheDir() string {
	if d := os.Getenv("USAGEAI_CACHE_DIR"); d != "" {
		return d
	}
	base, err := os.UserCacheDir()
	if runtime.GOOS == "windows" {
		return filepath.Join(DataDir(), "Cache") // UserCacheDir is %LOCALAPPDATA% itself
	}
	if err != nil {
		return filepath.Join(DataDir(), "cache")
	}
	if runtime.GOOS == "darwin" {
		return filepath.Join(base, "UsageAI-Bar")
	}
	return filepath.Join(base, "usageai-bar")
}

// Ledger is the ledger file.
func Ledger() string { return filepath.Join(DataDir(), "ledger.gob") }
