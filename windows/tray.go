package main

import (
	"fmt"
	"time"

	"github.com/wailsapp/wails/v3/pkg/application"
)

const frameEvery = 125 * time.Millisecond

// trayMenu keeps the items whose text changes.
type trayMenu struct {
	menu                                  *application.Menu
	status, open, settings, refresh, quit *application.MenuItem
}

func (a *App) buildTray() {
	m := &trayMenu{menu: a.app.NewMenu()}
	m.status = m.menu.Add("").SetEnabled(false)
	m.menu.AddSeparator()
	m.open = m.menu.Add("").OnClick(func(*application.Context) { a.showPanel("panel") })
	m.settings = m.menu.Add("").OnClick(func(*application.Context) { a.showPanel("settings") })
	m.refresh = m.menu.Add("").OnClick(func(*application.Context) { a.Refresh() })
	m.menu.AddSeparator()
	m.quit = m.menu.Add("").OnClick(func(*application.Context) { a.Quit() })

	a.tray = a.app.SystemTray.New()
	a.tray.SetMenu(m.menu)
	a.tray.AttachWindow(a.window).WindowOffset(8).WindowDebounce(200 * time.Millisecond)
	a.menu = m
	a.updateTray()
	go a.animate()
}

// showPanel opens the panel on the given view ("panel" or "settings").
func (a *App) showPanel(view string) {
	a.app.Event.Emit("view", view)
	a.tray.ShowWindow()
}

// statusText is the line in the tray menu and tooltip, as chosen in Settings.
func (a *App) statusText(p Preferences, lang string) string {
	if a.snap == nil {
		return tr(lang, "Reading your logs…")
	}
	code, rate := display(p, a.snap)
	period := func(id string) (float64, int64) {
		x := a.snap.Periods[id]
		return x.Cost, x.Tokens.Total
	}
	switch p.TrayText {
	case "week_cost":
		c, _ := period("week")
		return tr(lang, "This week") + " ~" + money(c, rate, code, lang)
	case "today_tokens":
		_, t := period("today")
		return tr(lang, "Today") + " " + tokens(t, lang) + " " + tr(lang, "tokens")
	}
	c, t := period("today")
	return fmt.Sprintf("%s ~%s · %s %s", tr(lang, "Today"), money(c, rate, code, lang), tokens(t, lang), tr(lang, "tokens"))
}

// updateTray refreshes the tooltip, the menu texts and the icon.
func (a *App) updateTray() {
	if a.tray == nil {
		return
	}
	a.mu.Lock()
	p := a.prefs
	lang := language(p.Language)
	status := a.statusText(p, lang)
	a.mu.Unlock()

	tip := appName
	if p.TrayText != "none" {
		tip += "\n" + status
	}
	a.tray.SetTooltip(tip)
	m := a.menu
	m.status.SetLabel(status)
	m.open.SetLabel(tr(lang, "Open UsageAI Bar"))
	m.settings.SetLabel(tr(lang, "Settings…"))
	m.refresh.SetLabel(tr(lang, "Refresh"))
	m.quit.SetLabel(tr(lang, "Quit"))
	m.menu.Update()
	a.drawIcon(time.Now())
	if a.wake != nil {
		select {
		case a.wake <- struct{}{}:
		default:
		}
	}
}

func (a *App) needsAnimation(now time.Time) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.prefs.Character == "none" {
		return false
	}
	if now.Sub(a.hopAt) < 700*time.Millisecond {
		return true
	}
	for _, s := range a.sessions {
		if s.State == "working" {
			return true
		}
	}
	return false
}

// animate redraws the character only while a tool works or after a turn finishes (0% CPU idle).
func (a *App) animate() {
	for range a.wake {
		if !a.needsAnimation(time.Now()) {
			continue
		}
		t := time.NewTicker(frameEvery)
		for now := range t.C {
			a.drawIcon(now)
			if !a.needsAnimation(now) {
				break
			}
		}
		t.Stop()
	}
}

// drawIcon sets the frame for this moment, skipping the work when it has not changed.
func (a *App) drawIcon(now time.Time) {
	a.mu.Lock()
	kind := a.prefs.Character
	working := ""
	for _, s := range a.sessions {
		if s.State == "working" {
			working = s.Provider
			break
		}
	}
	hop := 0.0
	if d := now.Sub(a.hopAt); d < 700*time.Millisecond {
		hop = float64(d) / float64(700*time.Millisecond)
	}
	phase := 0.0
	if working != "" {
		phase = float64(now.UnixMilli()%1000) / 1000
		phase = float64(int(phase*8)) / 8 // 8 frames a cycle
	}
	hop = float64(int(hop*8)) / 8
	if kind == "none" {
		kind, phase, hop, working = "bit", 0, 0, ""
	}
	key := fmt.Sprintf("%s|%.3f|%.3f|%s", kind, phase, hop, working)
	if key == a.shown {
		a.mu.Unlock()
		return
	}
	a.shown = key
	a.mu.Unlock()

	accent := providerColor(working)
	size := trayIconSize()
	a.tray.SetIcon(renderIcon(kind, phase, hop, working != "", accent, inkDark, size))
	a.tray.SetDarkModeIcon(renderIcon(kind, phase, hop, working != "", accent, inkLight, size))
}
