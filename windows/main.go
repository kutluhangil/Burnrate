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
			OnSecondInstanceLaunch: func(application.SecondInstanceData) { a.showPanel("panel") },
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
		BackgroundColour: application.NewRGB(13, 10, 9),
		URL:              "/",
		Windows:          application.WindowsWindow{HiddenOnTaskbar: true},
	})
	a.window.OnWindowEvent(events.Common.WindowShow, func(*application.WindowEvent) {
		app.Event.Emit("opened", true)
	})
	a.buildTray()
	a.core.start(a.prefs.coreFlags())
	if err := app.Run(); err != nil {
		log.Fatal(err)
	}
}
