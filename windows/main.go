// Command burnrate is the Windows tray app: a panel over burnrate-core's NDJSON events, with
// the same content as the macOS menu bar app and the Linux GTK app.
package main

import (
	"io/fs"
	"log"

	"github.com/wailsapp/wails/v3/pkg/application"
	"github.com/wailsapp/wails/v3/pkg/events"
)

func main() {
	if err := migrateLegacy(); err != nil {
		log.Println("moving the UsageAI Bar settings:", err)
	}
	a := newApp()
	assets, _ := fs.Sub(frontend, "frontend")
	app := application.New(application.Options{
		Name:        appName,
		Description: "AI coding usage in the tray",
		Services:    []application.Service{application.NewService(a), application.NewService(a.notifier)},
		Assets:      application.AssetOptions{Handler: application.BundledAssetFileServer(assets)},
		SingleInstance: &application.SingleInstanceOptions{
			UniqueID:               "io.github.kutluhangil.Burnrate",
			OnSecondInstanceLaunch: func(application.SecondInstanceData) { a.showPanel() },
		},
		Windows: application.WindowsOptions{DisableQuitOnLastWindowClosed: true},
		Mac:     application.MacOptions{ActivationPolicy: application.ActivationPolicyAccessory},
		OnShutdown: func() {
			a.core.stop()
		},
	})
	a.app = app
	a.window = app.Window.NewWithOptions(application.WebviewWindowOptions{
		Name:             "panel",
		Title:            appName,
		Width:            380,
		Height:           640,
		Frameless:        true,
		Hidden:           true,
		DisableResize:    true,
		AlwaysOnTop:      true,
		BackgroundColour: application.NewRGB(0xef, 0xe4, 0xd4),
		URL:              "/",
		Windows:          application.WindowsWindow{HiddenOnTaskbar: true},
	})
	a.window.OnWindowEvent(events.Common.WindowShow, func(*application.WindowEvent) {
		app.Event.Emit("opened", true)
		a.startDocker()
	})
	a.window.OnWindowEvent(events.Common.WindowHide, func(*application.WindowEvent) { a.stopDocker() })

	settingsURL := "/?window=settings"
	if !a.prefs.WelcomeDone {
		settingsURL += "&page=welcome"
	}
	// Settings is a window of its own with the system title bar, tinted sand like the panel.
	sand, ink := application.NewRGBPtr(0xef, 0xe4, 0xd4), application.NewRGBPtr(0x1d, 0x18, 0x13)
	title := &application.WindowTheme{TitleBarColour: sand, TitleTextColour: ink, BorderColour: sand}
	a.settings = app.Window.NewWithOptions(application.WebviewWindowOptions{
		Name:             "settings",
		Title:            appName,
		Width:            820,
		Height:           620,
		MinWidth:         680,
		MinHeight:        480,
		Hidden:           true,
		BackgroundColour: application.NewRGB(0xef, 0xe4, 0xd4),
		URL:              settingsURL,
		Windows: application.WindowsWindow{
			Theme:       application.Light,
			CustomTheme: application.ThemeSettings{LightModeActive: title, LightModeInactive: title, DarkModeActive: title, DarkModeInactive: title},
		},
	})
	a.settings.RegisterHook(events.Common.WindowClosing, func(e *application.WindowEvent) {
		e.Cancel()
		a.settings.Hide()
	})
	a.buildTray()
	a.core.start(a.prefs.coreFlags())
	go a.StatusLine()
	if !a.prefs.WelcomeDone {
		app.Event.OnApplicationEvent(events.Common.ApplicationStarted, func(*application.ApplicationEvent) {
			a.OpenSettings("welcome")
		})
	}
	if err := app.Run(); err != nil {
		log.Fatal(err)
	}
}
