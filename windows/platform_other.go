//go:build !windows

package main

import (
	"os"
	"os/exec"
	"strings"
)

// The app is built for Windows; these let it build and run its tests on the Mac.

const exeSuffix = ""

func hideConsole(*exec.Cmd) {}

func setLaunchAtLogin(bool) error { return nil }

func migrateLegacyAutostart() error { return nil }

func chime() {}

func systemLanguage() string { return strings.ToLower(os.Getenv("LANG")) }

func trayIconSize() int { return 32 }
