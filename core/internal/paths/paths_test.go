package paths

import (
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func isolate(t *testing.T) {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("folders follow %LOCALAPPDATA%")
	}
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_DATA_HOME", "")
	t.Setenv("XDG_CACHE_HOME", "")
	t.Setenv("BURNRATE_DATA_DIR", "")
	t.Setenv("BURNRATE_CACHE_DIR", "")
}

func write(t *testing.T, path, body string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
		t.Fatal(err)
	}
}

func read(t *testing.T, path string) string {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestMigrateLegacyMovesOldFolders(t *testing.T) {
	isolate(t)
	write(t, filepath.Join(dataDir(legacy, legacyLower), "ledger.gob"), "old ledger")
	write(t, filepath.Join(cacheDir(legacy, legacyLower), "prices.json"), "old prices")

	if err := MigrateLegacy(); err != nil {
		t.Fatal(err)
	}
	if got := read(t, Ledger()); got != "old ledger" {
		t.Fatalf("ledger = %q", got)
	}
	if got := read(t, filepath.Join(CacheDir(), "prices.json")); got != "old prices" {
		t.Fatalf("cache = %q", got)
	}
	if _, err := os.Stat(dataDir(legacy, legacyLower)); !os.IsNotExist(err) {
		t.Fatalf("legacy data folder still there: %v", err)
	}
}

func TestMigrateLegacyKeepsExistingNewFolder(t *testing.T) {
	isolate(t)
	write(t, filepath.Join(dataDir(legacy, legacyLower), "ledger.gob"), "old ledger")
	write(t, Ledger(), "new ledger")

	if err := MigrateLegacy(); err != nil {
		t.Fatal(err)
	}
	if got := read(t, Ledger()); got != "new ledger" {
		t.Fatalf("ledger = %q, the new folder must win", got)
	}
	if got := read(t, filepath.Join(dataDir(legacy, legacyLower), "ledger.gob")); got != "old ledger" {
		t.Fatalf("legacy ledger = %q, it must stay untouched", got)
	}
}

func TestMigrateLegacyWithoutOldFoldersDoesNothing(t *testing.T) {
	isolate(t)
	if err := MigrateLegacy(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(DataDir()); !os.IsNotExist(err) {
		t.Fatalf("data folder created without reason: %v", err)
	}
}
