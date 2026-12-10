package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

// Preferences are the same choices as the macOS and Linux apps, kept in
// %APPDATA%\Burnrate\settings.json. Amounts are in USD.
type Preferences struct {
	TrayText         string             `json:"tray_text"`
	DefaultPeriod    string             `json:"default_period"`
	Character        string             `json:"character"`
	ShowWorkingText  bool               `json:"show_working_text"`
	ShowWorkingTimer bool               `json:"show_working_timer"`
	Sound            string             `json:"sound"`
	Disabled         []string           `json:"disabled"`
	RefreshPrices    bool               `json:"refresh_prices"`
	Subscriptions    map[string]float64 `json:"subscriptions"`
	Language         string             `json:"language"`
	LaunchAtLogin    bool               `json:"launch_at_login"`
	Currency         string             `json:"currency"`
	FetchRates       bool               `json:"fetch_rates"`
	ManualRates      map[string]float64 `json:"manual_rates"`
	DailyBudget      float64            `json:"daily_budget"`
	MonthlyBudget    float64            `json:"monthly_budget"`
	Last30           bool               `json:"show_last30"`
	Quotas           bool               `json:"show_quotas"` // live quota over the network
	PanelOrder       []string           `json:"panel_order"`
	HiddenTiles      []string           `json:"hidden_tiles"`
	OpenOnTool       bool               `json:"open_on_tool"`
	LimitAlerts      bool               `json:"limit_alerts"`
	Plans            map[string]string  `json:"plans"`
	WelcomeDone      bool               `json:"welcome_done"`
}

var (
	trayTexts  = []string{"none", "today_cost", "week_cost", "today_tokens"}
	characters = []string{"claude", "none"}
	sounds     = []string{"off", "every_turn", "long_turns"}
	currencies = []string{"USD", "EUR", "TRY"}
	periodIDs  = []string{"today", "week", "month", "year", "all"}
	providers  = []string{"claude", "codex", "gemini", "antigravity", "copilot"}
	// tiles are Overview's boxes in their default order, as on the Mac without its Mac box.
	tiles       = []string{"cost", "limits", "tokens", "active", "spend", "tools", "projects", "sessions", "docker", "coverage"}
	hiddenTiles = []string{"projects", "docker", "coverage"}
	planChoices = map[string][]string{"claude": {"pro", "max-5x", "max-20x"}, "copilot": {"pro", "pro-plus", "max", "business", "enterprise"}}
)

func defaultPreferences() Preferences {
	return Preferences{
		TrayText: "today_cost", DefaultPeriod: "today", Character: "claude", ShowWorkingText: true, Sound: "long_turns",
		Disabled: []string{}, RefreshPrices: true, Subscriptions: map[string]float64{},
		Language: "system", Currency: "USD", FetchRates: true, ManualRates: map[string]float64{},
		PanelOrder: slices.Clone(tiles), HiddenTiles: slices.Clone(hiddenTiles), OpenOnTool: true, LimitAlerts: true,
		Plans: map[string]string{},
	}
}

func configDir() string {
	if d := os.Getenv("BURNRATE_CONFIG_DIR"); d != "" {
		return d
	}
	base, err := os.UserConfigDir()
	if err != nil {
		home, _ := os.UserHomeDir()
		base = home
	}
	return filepath.Join(base, "Burnrate")
}

func loadPreferences(path string) Preferences {
	p := defaultPreferences()
	if data, err := os.ReadFile(path); err == nil {
		_ = json.Unmarshal(data, &p)
	}
	return p.normalized()
}

// normalized replaces unknown values with defaults, so an old or hand-edited file still works.
func (p Preferences) normalized() Preferences {
	d := defaultPreferences()
	pick := func(v string, allowed []string, def string) string {
		if slices.Contains(allowed, v) {
			return v
		}
		return def
	}
	p.TrayText = pick(p.TrayText, trayTexts, d.TrayText)
	p.Character = pick(p.Character, characters, d.Character)
	p.Sound = pick(p.Sound, sounds, d.Sound)
	p.Currency = pick(p.Currency, currencies, d.Currency)
	p.DefaultPeriod = pick(p.DefaultPeriod, append(slices.Clone(periodIDs), "last30"), d.DefaultPeriod)
	p.Language = pick(p.Language, []string{"system", "en", "tr"}, d.Language)
	if p.Subscriptions == nil {
		p.Subscriptions = map[string]float64{}
	}
	if p.ManualRates == nil {
		p.ManualRates = map[string]float64{}
	}
	disabled := []string{}
	for _, id := range p.Disabled {
		if slices.Contains(providers, id) && !slices.Contains(disabled, id) {
			disabled = append(disabled, id)
		}
	}
	slices.Sort(disabled)
	p.Disabled = disabled
	p.PanelOrder = tileOrder(p.PanelOrder)
	hidden := []string{}
	for _, id := range p.HiddenTiles {
		if slices.Contains(tiles, id) && !slices.Contains(hidden, id) {
			hidden = append(hidden, id)
		}
	}
	p.HiddenTiles = hidden
	plans := map[string]string{}
	for id, plan := range p.Plans {
		if slices.Contains(planChoices[id], plan) {
			plans[id] = plan
		}
	}
	p.Plans = plans
	p.DailyBudget = max(0, p.DailyBudget)
	p.MonthlyBudget = max(0, p.MonthlyBudget)
	return p
}

// tileOrder reads a stored order back: unknown names dropped, boxes added since put where they belong.
func tileOrder(stored []string) []string {
	order := []string{}
	for _, id := range stored {
		if slices.Contains(tiles, id) && !slices.Contains(order, id) {
			order = append(order, id)
		}
	}
	for i, id := range tiles {
		if slices.Contains(order, id) {
			continue
		}
		at := 0
		for j := i - 1; j >= 0; j-- {
			if k := slices.Index(order, tiles[j]); k >= 0 {
				at = k + 1
				break
			}
		}
		order = slices.Insert(order, at, id)
	}
	return order
}

func (p Preferences) save(path string) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	data, err := json.MarshalIndent(p, "", "  ")
	if err != nil {
		return err
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

// coreFlags are the watch flags these choices need; a change restarts the core.
func (p Preferences) coreFlags() []string {
	var flags []string
	if !p.RefreshPrices {
		flags = append(flags, "--offline")
	}
	if len(p.Disabled) > 0 {
		flags = append(flags, "--disable", strings.Join(p.Disabled, ","))
	}
	if p.Currency == "USD" || !p.FetchRates {
		flags = append(flags, "--no-fx")
	}
	if p.Quotas {
		flags = append(flags, "--quotas")
	}
	if len(p.Plans) > 0 {
		var plans []string
		for _, id := range []string{"claude", "copilot"} {
			if plan := p.Plans[id]; plan != "" {
				plans = append(plans, id+"="+plan)
			}
		}
		flags = append(flags, "--plan", strings.Join(plans, ","))
	}
	return flags
}
