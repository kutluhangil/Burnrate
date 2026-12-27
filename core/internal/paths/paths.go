// Package paths says where burnrate-core keeps its ledger and caches.
package paths

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
)

// Folder names: Title case on macOS and Windows, lower case on Linux. The legacy pair is the
// app's name before it became Burnrate (UsageAI Bar); MigrateLegacy moves those folders once.
const (
	name        = "Burnrate"
	nameLower   = "burnrate"
	legacy      = "UsageAI-Bar"
	legacyLower = "usageai-bar"
)

// DataDir holds the ledger. BURNRATE_DATA_DIR overrides it (tests, portable setups).
// macOS: ~/Library/Application Support/Burnrate; Windows: %LOCALAPPDATA%\Burnrate;
// Linux: $XDG_DATA_HOME/burnrate.
func DataDir() string {
	if d := os.Getenv("BURNRATE_DATA_DIR"); d != "" {
		return d
	}
	return dataDir(name, nameLower)
}

// CacheDir holds the downloaded price catalog. BURNRATE_CACHE_DIR overrides it.
func CacheDir() string {
	if d := os.Getenv("BURNRATE_CACHE_DIR"); d != "" {
		return d
	}
	return cacheDir(name, nameLower)
}

// GeminiDir is where Gemini CLI and Antigravity keep their files: ~/.gemini, or
// BURNRATE_GEMINI_DIR (the sandboxed macOS app, whose home folder is its container).
func GeminiDir() string {
	if d := os.Getenv("BURNRATE_GEMINI_DIR"); d != "" {
		return d
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return ""
	}
	return filepath.Join(home, ".gemini")
}

// Ledger is the ledger file.
func Ledger() string { return filepath.Join(DataDir(), "ledger.gob") }

// MigrateLegacy moves the data and cache folders of the old UsageAI Bar name to the Burnrate
// ones, once: only when the old folder exists and the new one does not. Folders set through
// the environment are left alone.
func MigrateLegacy() error {
	var errs []error
	if os.Getenv("BURNRATE_DATA_DIR") == "" {
		errs = append(errs, move(dataDir(legacy, legacyLower), dataDir(name, nameLower)))
	}
	if os.Getenv("BURNRATE_CACHE_DIR") == "" && runtime.GOOS != "windows" {
		// On Windows the cache lives inside the data folder and moves with it.
		errs = append(errs, move(cacheDir(legacy, legacyLower), cacheDir(name, nameLower)))
	}
	return errors.Join(errs...)
}

func move(from, to string) error {
	if _, err := os.Stat(to); !errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if _, err := os.Stat(from); err != nil {
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
		return err
	}
	return os.Rename(from, to)
}

func dataDir(title, lower string) string {
	home, _ := os.UserHomeDir()
	switch runtime.GOOS {
	case "darwin":
		return filepath.Join(home, "Library", "Application Support", title)
	case "windows":
		if local := os.Getenv("LOCALAPPDATA"); local != "" {
			return filepath.Join(local, title)
		}
		return filepath.Join(home, "AppData", "Local", title)
	}
	if x := os.Getenv("XDG_DATA_HOME"); x != "" {
		return filepath.Join(x, lower)
	}
	return filepath.Join(home, ".local", "share", lower)
}

func cacheDir(title, lower string) string {
	if runtime.GOOS == "windows" {
		return filepath.Join(dataDir(title, lower), "Cache") // UserCacheDir is %LOCALAPPDATA% itself
	}
	base, err := os.UserCacheDir()
	if err != nil {
		return filepath.Join(dataDir(title, lower), "cache")
	}
	if runtime.GOOS == "darwin" {
		return filepath.Join(base, title)
	}
	return filepath.Join(base, lower)
}
