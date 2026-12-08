package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestMoveIfMissing(t *testing.T) {
	root := t.TempDir()
	from, to := filepath.Join(root, "UsageAI-Bar"), filepath.Join(root, "Burnrate")
	if err := os.MkdirAll(from, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(from, "settings.json"), []byte(`{"currency":"TRY"}`), 0o600); err != nil {
		t.Fatal(err)
	}

	if err := moveIfMissing(from, to); err != nil {
		t.Fatal(err)
	}
	if got := loadPreferences(filepath.Join(to, "settings.json")); got.Currency != "TRY" {
		t.Fatalf("currency = %q after the move", got.Currency)
	}

	if err := os.MkdirAll(from, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := moveIfMissing(from, to); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(from); err != nil {
		t.Fatalf("an existing Burnrate folder must not be replaced: %v", err)
	}
}
