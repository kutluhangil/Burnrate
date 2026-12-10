package main

import (
	"context"
	"encoding/json"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/wailsapp/wails/v3/pkg/application"
	"github.com/wailsapp/wails/v3/pkg/services/notifications"
)

const appName = "Burnrate"

// version is set at build time with -ldflags "-X main.version=…".
var version = "dev"

// App owns the core process, the preferences and the tray, and is the service the window calls.
type App struct {
	app      *application.App
	window   *application.WebviewWindow
	settings *application.WebviewWindow
	tray     *application.SystemTray
	menu     *trayMenu
	notifier *notifications.NotificationService
	core     *core
	budget   *budgetWatcher
	path     string
	wake     chan struct{}

	mu         sync.Mutex
	drawMu     sync.Mutex
	prefs      Preferences
	snap       *snapshot
	snapRaw    json.RawMessage
	quotaRaw   json.RawMessage
	statusRaw  json.RawMessage
	dockerRaw  json.RawMessage
	docker     dockerWatch
	toldLimits map[string]bool
	sessions   []session
	problems   map[string]string
	updated    time.Time
	hopAt      time.Time
	shown      string // the tray frame on screen
}

// State is everything the window draws.
type State struct {
	Snapshot json.RawMessage   `json:"snapshot"`
	Quota    json.RawMessage   `json:"quota"`
	Status   json.RawMessage   `json:"statusline"`
	Docker   json.RawMessage   `json:"docker"`
	Sessions []session         `json:"sessions"`
	Problems map[string]string `json:"problems"`
	Prefs    Preferences       `json:"prefs"`
	Updated  string            `json:"updated"`
	Version  string            `json:"version"`
	Language string            `json:"language"`
}

func newApp() *App {
	path := filepath.Join(configDir(), "settings.json")
	a := &App{
		path:       path,
		prefs:      loadPreferences(path),
		problems:   map[string]string{},
		toldLimits: map[string]bool{},
		budget:     newBudgetWatcher(filepath.Join(configDir(), "budget.json")),
		notifier:   notifications.New(),
		wake:       make(chan struct{}, 1),
	}
	a.core = &core{binary: coreBinary(), handler: a}
	return a
}

// --- Called from the window ----------------------------------------------------------------

// State returns what the window shows.
func (a *App) State() State {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.stateLocked()
}

func (a *App) stateLocked() State {
	prefs := a.prefs
	prefs.Disabled = slices.Clone(a.prefs.Disabled)
	prefs.Subscriptions = maps.Clone(a.prefs.Subscriptions)
	prefs.ManualRates = maps.Clone(a.prefs.ManualRates)
	prefs.Plans = maps.Clone(a.prefs.Plans)
	prefs.PanelOrder = slices.Clone(a.prefs.PanelOrder)
	prefs.HiddenTiles = slices.Clone(a.prefs.HiddenTiles)
	s := State{
		Snapshot: a.snapRaw,
		Quota:    a.quotaRaw,
		Status:   a.statusRaw,
		Docker:   a.dockerRaw,
		Sessions: slices.Clone(a.sessions),
		Problems: maps.Clone(a.problems),
		Prefs:    prefs,
		Version:  version,
		Language: language(a.prefs.Language),
	}
	if !a.updated.IsZero() {
		s.Updated = a.updated.Format(time.RFC3339)
	}
	if s.Sessions == nil {
		s.Sessions = []session{}
	}
	if s.Problems == nil {
		s.Problems = map[string]string{}
	}
	return s
}

// SavePrefs stores new preferences, restarting the core only when its flags change.
func (a *App) SavePrefs(p Preferences) State {
	p = p.normalized()
	a.mu.Lock()
	old := a.prefs
	a.prefs = p
	if p.Quotas != old.Quotas && !p.Quotas {
		a.quotaRaw = nil
	}
	a.mu.Unlock()
	if err := p.save(a.path); err != nil {
		a.problem("settings", err.Error())
	}
	if p.LaunchAtLogin != old.LaunchAtLogin {
		if err := setLaunchAtLogin(p.LaunchAtLogin); err != nil {
			a.problem("autostart", err.Error())
		}
	}
	if !slices.Equal(p.coreFlags(), old.coreFlags()) {
		a.core.start(p.coreFlags())
	}
	if slices.Contains(p.HiddenTiles, "docker") {
		a.stopDocker()
	} else if a.window != nil && a.window.IsVisible() {
		a.startDocker()
	}
	a.updateTray()
	a.push()
	return a.State()
}

// Refresh restarts the core: logs are reread and prices refreshed now.
func (a *App) Refresh() {
	a.mu.Lock()
	flags := a.prefs.coreFlags()
	a.mu.Unlock()
	a.core.start(flags)
}

// Export saves the history as "csv" or "json" where the user chooses; "" when cancelled.
func (a *App) Export(kind string) (string, error) {
	a.mu.Lock()
	snap, raw := a.snap, a.snapRaw
	a.mu.Unlock()
	if snap == nil {
		return "", fmt.Errorf("no data yet")
	}
	data := []byte(dailyCSV(snap))
	if kind == "json" {
		data = raw
	} else {
		kind = "csv"
	}
	name := "burnrate-" + time.Now().Format("2006-01-02") + "." + kind
	path, err := a.app.Dialog.SaveFile().SetFilename(name).
		AddFilter(strings.ToUpper(kind), "*."+kind).PromptForSingleSelection()
	if err != nil || path == "" {
		return "", err
	}
	if !strings.HasSuffix(strings.ToLower(path), "."+kind) {
		path += "." + kind
	}
	return path, os.WriteFile(path, data, 0o644)
}

// CheckUpdate asks GitHub Releases for a newer version; called only when the user clicks.
func (a *App) CheckUpdate() UpdateStatus {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	return checkLatestRelease(ctx, version, runtime.GOARCH, latestReleaseURL)
}

// OpenURL opens an HTTPS link in the default browser.
func (a *App) OpenURL(raw string) {
	if a.app != nil && strings.HasPrefix(raw, "https://") {
		_ = a.app.Browser.OpenURL(raw)
	}
}

// Hide closes the panel.
func (a *App) Hide() { a.window.Hide() }

// OpenSettings shows the Settings window on a page ("general", "layout", …; "welcome" for the
// first-run steps) and closes the panel.
func (a *App) OpenSettings(page string) {
	if a.settings == nil {
		return
	}
	a.window.Hide()
	a.app.Event.Emit("page", page)
	a.settings.Show()
	a.settings.Focus()
}

// CloseSettings hides the Settings window; it stays loaded for the next time.
func (a *App) CloseSettings() {
	if a.settings != nil {
		a.settings.Hide()
	}
}

// Quit stops the core (it saves its ledger) and exits.
func (a *App) Quit() { a.app.Quit() }

// --- Core events ---------------------------------------------------------------------------

func (a *App) coreEvent(e event) {
	switch e.Type {
	case "snapshot":
		var s snapshot
		if json.Unmarshal(e.raw, &s) != nil {
			return
		}
		a.mu.Lock()
		a.snap, a.snapRaw, a.updated = &s, e.raw, time.Now()
		delete(a.problems, "core")
		prefs := a.prefs
		a.mu.Unlock()
		a.notifyBudget(a.budget.check(&s, prefs.DailyBudget, prefs.MonthlyBudget), prefs, &s)
		a.notifyLimits(s.Limits, prefs)
	case "activity":
		a.mu.Lock()
		a.sessions = e.Sessions
		a.mu.Unlock()
	case "done":
		a.mu.Lock()
		a.hopAt = time.Now()
		sound := a.prefs.Sound
		a.mu.Unlock()
		if sound == "every_turn" || (sound == "long_turns" && e.DurationS >= 120) {
			chime()
		}
	case "error":
		a.problem(e.Source, e.Message)
		return
	case "quota":
		a.mu.Lock()
		a.quotaRaw = e.raw
		a.mu.Unlock()
	default:
		return
	}
	a.updateTray()
	a.push()
}

func (a *App) coreFailed(err error) {
	a.mu.Lock()
	lang := language(a.prefs.Language)
	a.mu.Unlock()
	msg := tr(lang, "burnrate-core was not found.")
	if err != errNoCore {
		msg = tr(lang, "burnrate-core stopped:") + " " + err.Error()
	}
	a.problem("core", msg)
}

func (a *App) problem(source, message string) {
	a.mu.Lock()
	a.problems[source] = message
	a.mu.Unlock()
	a.push()
}

// push sends the state to the window.
func (a *App) push() {
	if a.app != nil {
		a.app.Event.Emit("state", a.State())
	}
}

func (a *App) notifyBudget(due []alert, p Preferences, s *snapshot) {
	if len(due) == 0 || a.app == nil {
		return
	}
	lang := language(p.Language)
	code, rate := display(p, s)
	titles := map[string]string{
		"today#100": "Today's budget reached", "today#80": "Today's budget almost used",
		"month#100": "This month's budget reached", "month#80": "This month's budget almost used",
	}
	for _, d := range due {
		body := strings.NewReplacer("{used}", money(d.Used, rate, code, lang), "{limit}", money(d.Limit, rate, code, lang)).
			Replace(tr(lang, "{used} of {limit}"))
		_ = a.notifier.SendNotification(notifications.NotificationOptions{
			ID:    fmt.Sprintf("budget-%s-%d", d.Period, d.Level),
			Title: tr(lang, titles[fmt.Sprintf("%s#%d", d.Period, d.Level)]),
			Body:  body,
		})
	}
}
