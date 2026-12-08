package main

import (
	"os"
	"os/exec"
	"strings"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

const exeSuffix = ".exe"

const runKey = `Software\Microsoft\Windows\CurrentVersion\Run`

// hideConsole keeps the core from opening a console window.
func hideConsole(cmd *exec.Cmd) {
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: windows.CREATE_NO_WINDOW}
}

// setLaunchAtLogin adds or removes the app under the current user's Run key.
func setLaunchAtLogin(on bool) error {
	k, _, err := registry.CreateKey(registry.CURRENT_USER, runKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer k.Close()
	if !on {
		if err := k.DeleteValue(appName); err != nil && err != registry.ErrNotExist {
			return err
		}
		return nil
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	return k.SetStringValue(appName, `"`+exe+`"`)
}

// migrateLegacyAutostart replaces the Run entry the app wrote under its old name.
func migrateLegacyAutostart() error {
	k, err := registry.OpenKey(registry.CURRENT_USER, runKey, registry.QUERY_VALUE|registry.SET_VALUE)
	if err != nil {
		return nil
	}
	defer k.Close()
	if _, _, err := k.GetStringValue(legacyName); err != nil {
		return nil
	}
	if err := k.DeleteValue(legacyName); err != nil {
		return err
	}
	return setLaunchAtLogin(true)
}

var playSound = windows.NewLazySystemDLL("winmm.dll").NewProc("PlaySoundW")

// chime plays the system notification sound without waiting for it.
func chime() {
	const sndAlias, sndAsync, sndNoDefault = 0x00010000, 0x0001, 0x0002
	name, _ := windows.UTF16PtrFromString("SystemAsterisk")
	_, _, _ = playSound.Call(uintptr(unsafe.Pointer(name)), 0, sndAlias|sndAsync|sndNoDefault)
}

// systemLanguage is the first Windows display language, as "tr-TR" or "en-US".
func systemLanguage() string {
	langs, err := windows.GetUserPreferredUILanguages(windows.MUI_LANGUAGE_NAME)
	if err != nil || len(langs) == 0 {
		return "en"
	}
	return strings.ToLower(langs[0])
}

var getSystemMetrics = windows.NewLazySystemDLL("user32.dll").NewProc("GetSystemMetrics")

// trayIconSize is the notification area's icon size in pixels at the current scale.
func trayIconSize() int {
	const smCxSmIcon = 49
	if n, _, _ := getSystemMetrics.Call(smCxSmIcon); n >= 16 && n <= 64 {
		return int(n)
	}
	return 32
}
