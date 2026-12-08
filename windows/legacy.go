package main

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
)

// legacyName is the app's name before it became Burnrate. Settings saved under it move once.
const legacyName = "UsageAI Bar"

// migrateLegacy moves %APPDATA%\UsageAI-Bar to %APPDATA%\Burnrate when only the old folder
// exists, and turns the old launch-at-login entry into the new one. The core moves its own
// data folder (the ledger) the same way.
func migrateLegacy() error {
	errs := []error{migrateLegacyAutostart()}
	if os.Getenv("BURNRATE_CONFIG_DIR") == "" {
		newDir := configDir()
		errs = append(errs, moveIfMissing(filepath.Join(filepath.Dir(newDir), "UsageAI-Bar"), newDir))
	}
	return errors.Join(errs...)
}

func moveIfMissing(from, to string) error {
	if _, err := os.Stat(to); !errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if _, err := os.Stat(from); err != nil {
		return nil
	}
	return os.Rename(from, to)
}
