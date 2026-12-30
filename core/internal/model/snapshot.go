// Package model is the NDJSON contract between burnrate-core and the apps (docs/API.md).
// Change it together with UsageCore/Snapshot.swift, linux/burnrate/model.py,
// docs/API.md and testdata/snapshot-v1.json.
package model

import "time"

// Version is the schema version carried in every snapshot. Bump it on breaking changes.
const Version = 1

// Provider ids.
const (
	Claude      = "claude"
	Codex       = "codex"
	Antigravity = "antigravity"
	Gemini      = "gemini"
	Copilot     = "copilot"
)

// PeriodIDs lists the periods in display order.
var PeriodIDs = []string{"today", "week", "month", "year", "all"}

// Last30 is the rolling period of the last 30 days, today included. Snapshots carry it besides
// PeriodIDs; the apps show it only when asked to.
const Last30 = "last30"

// Source states reported in Coverage.Sources.
const (
	SourceOK       = "ok"
	SourcePartial  = "partial"
	SourceMissing  = "missing"
	SourceError    = "error"
	SourceDisabled = "disabled"
)

// Session states reported in activity events.
const (
	StateWorking = "working"
	StateIdle    = "idle"
)

type Snapshot struct {
	Type        string            `json:"type"`
	V           int               `json:"v"`
	GeneratedAt time.Time         `json:"generated_at"`
	Currency    string            `json:"currency"`
	Scan        Scan              `json:"scan"`
	Periods     map[string]Period `json:"periods"`
	Daily       []Day             `json:"daily"`
	Coverage    Coverage          `json:"coverage"`
	FX          *FX               `json:"fx,omitempty"`     // nil until rates were ever fetched
	Limits      []Limit           `json:"limits"`           // subscription limits measured on this machine
	Burst       *Burst            `json:"burst,omitempty"`  // an out-of-character hour of sub-agent work
	Recent      []RecentSession   `json:"recent_sessions"`  // the most recently active sessions
	Hourly      *Hourly           `json:"hourly,omitempty"` // the last 24 clock hours; nil without recent usage
	// QuotaSpend is Spend for the windows only the network quota knows, so they show what this
	// machine spent in them too.
	QuotaSpend []QuotaSpend `json:"quota_spend,omitempty"`
}

// Limit sources: Claude Code's status line (through Burnrate's hook), the last reading Claude Code
// saved for itself, the tool's own logs, or the plan the user picked, which is an estimate.
const (
	LimitStatusLine = "statusline"
	LimitCache      = "cache"
	LimitLogs       = "logs"
	LimitPlan       = "plan"
)

// Window confidence: measured is a reading of the window that is running now; stale is the last
// reading of a window that has since started over, so its percentage no longer holds.
// Derived is a plan-based estimate: spending measured here against a ceiling nobody publishes.
const (
	Measured = "measured"
	Stale    = "stale"
	Derived  = "derived"
)

// Limit is one tool's subscription limits as measured on this machine, without the network.
type Limit struct {
	ID         string        `json:"id"`
	Source     string        `json:"source"`
	Plan       string        `json:"plan,omitempty"`
	ObservedAt time.Time     `json:"observed_at"`
	Windows    []LimitWindow `json:"windows"`
}

// LimitWindow is one limit: how much of it is used and when it starts over. ID is session,
// weekly or monthly when the length says so, m<minutes> for other lengths, and model:<name> for
// a per-model exhaustion (Antigravity).
type LimitWindow struct {
	ID          string     `json:"id"`
	Label       string     `json:"label"`
	Minutes     int        `json:"minutes,omitempty"`
	UsedPercent float64    `json:"used_percent"`
	ResetsAt    *time.Time `json:"resets_at"`
	Confidence  string     `json:"confidence"`
	Pace        *Pace      `json:"pace,omitempty"` // where the window is heading by its reset
	// Spend is what this machine's logs spent in the running window and the ones before it,
	// newest first, priced at API rates; only windows the recent usage still covers.
	Spend []WindowSpend `json:"spend,omitempty"`
}

// QuotaSpend is what one network quota window and the ones before it spent, newest first.
type QuotaSpend struct {
	Provider string        `json:"provider"`
	Window   string        `json:"window"`
	Spend    []WindowSpend `json:"spend"`
}

// WindowSpend is the usage priced at API rates between Start and End (End is the reset; for the
// running window it lies ahead).
type WindowSpend struct {
	Start          time.Time `json:"start"`
	End            time.Time `json:"end"`
	Cost           float64   `json:"cost"`
	Tokens         int64     `json:"tokens"`
	UnpricedTokens int64     `json:"unpriced_tokens"`
}

// Pace is a projection, never a reading: the window's peak percentage before it resets, its risk
// band (healthy, at_risk, over) and when it would reach 100% if it does.
type Pace struct {
	ProjectedPercent float64    `json:"projected_percent"`
	Risk             string     `json:"risk"`
	ExhaustsAt       *time.Time `json:"exhausts_at"`
}

// Burst is the last hour of one tool's sub-agent work when it is Factor times this user's median
// agent hour.
type Burst struct {
	Provider       string    `json:"provider"`
	Since          time.Time `json:"since"`
	Tokens         int64     `json:"tokens"`
	Cost           float64   `json:"cost"`
	UnpricedTokens int64     `json:"unpriced_tokens"`
	Factor         float64   `json:"factor"`
}

// RecentSession is one recent session folded to a row. Model is the one that used the most tokens.
type RecentSession struct {
	Provider       string    `json:"provider"`
	Project        string    `json:"project,omitempty"`
	Model          string    `json:"model,omitempty"`
	StartedAt      time.Time `json:"started_at"`
	LastAt         time.Time `json:"last_at"`
	Tokens         int64     `json:"tokens"`
	Cost           float64   `json:"cost"`
	UnpricedTokens int64     `json:"unpriced_tokens"`
}

// FX holds units of each currency per US dollar, for display only.
type FX struct {
	Date  string             `json:"date"`
	Rates map[string]float64 `json:"rates"`
}

type Scan struct {
	State    string  `json:"state"` // "scanning" or "ready"
	Progress float64 `json:"progress"`
}

type Period struct {
	Start          *string         `json:"start"` // YYYY-MM-DD, nil for "all"
	Cost           float64         `json:"cost"`
	UnpricedTokens int64           `json:"unpriced_tokens"`
	Tokens         Tokens          `json:"tokens"`
	ActiveS        int64           `json:"active_s"`
	Sessions       int             `json:"sessions"`
	ByProvider     []ProviderTotal `json:"by_provider"`
	ByProject      []ProjectTotal  `json:"by_project"` // top projects by cost, then tokens
	// Forecast is the month's cost at its pace so far, carried to the month's end. Only the
	// month has one, from its third day on, when it has a priced cost.
	Forecast *float64 `json:"forecast,omitempty"`
}

// ProjectTotal is one project folder's usage across providers.
type ProjectTotal struct {
	Name           string   `json:"name"`
	Cost           float64  `json:"cost"`
	UnpricedTokens int64    `json:"unpriced_tokens"`
	Tokens         int64    `json:"tokens"`
	Providers      []string `json:"providers"` // ids, sorted
}

// Tokens holds the token buckets. Total is input + output + cache_read + cache_write;
// Reasoning is a subset of Output.
type Tokens struct {
	Input      int64 `json:"input"`
	Output     int64 `json:"output"`
	CacheRead  int64 `json:"cache_read"`
	CacheWrite int64 `json:"cache_write"`
	Reasoning  int64 `json:"reasoning"`
	Total      int64 `json:"total"`
}

type ProviderTotal struct {
	ID             string  `json:"id"`
	Cost           float64 `json:"cost"`
	UnpricedTokens int64   `json:"unpriced_tokens"`
	Tokens         Tokens  `json:"tokens"`
	ActiveS        int64   `json:"active_s"`
	Sessions       int     `json:"sessions"`
	Share          float64 `json:"share"`
	TopModel       *string `json:"top_model"`
}

type Day struct {
	Date string `json:"date"`
	// ActiveS merges the tools' overlapping minutes; the entries below count each tool on its own.
	ActiveS   int64               `json:"active_s,omitempty"`
	Providers map[string]DayEntry `json:"providers"`
}

type DayEntry struct {
	Cost    float64 `json:"cost"`
	Tokens  int64   `json:"tokens"`
	ActiveS int64   `json:"active_s"`
}

// Hourly is the usage of the last 24 clock hours, the running one included, beside the user's own
// usual hour: the median of every hour with usage in the kept 35 days.
type Hourly struct {
	TypicalCost   float64 `json:"typical_cost"`
	TypicalTokens int64   `json:"typical_tokens"`
	Hours         []Hour  `json:"hours"` // oldest first; hours without usage are left out
}

type Hour struct {
	Start          time.Time `json:"start"`
	Cost           float64   `json:"cost"`
	UnpricedTokens int64     `json:"unpriced_tokens"`
	Tokens         int64     `json:"tokens"`
}

type Coverage struct {
	UnpricedModels []string          `json:"unpriced_models"`
	Sources        map[string]string `json:"sources"`
	Files          map[string]int    `json:"files"`   // log files found per provider
	Skipped        map[string]int    `json:"skipped"` // lines that could not be read per provider
}

type Activity struct {
	Type     string    `json:"type"`
	Sessions []Session `json:"sessions"`
	// Agents counts the sub-agents at work by provider; providers without one are left out.
	Agents map[string]int `json:"agents,omitempty"`
}

type Session struct {
	Provider    string    `json:"provider"`
	Project     string    `json:"project"`
	State       string    `json:"state"`
	StartedAt   time.Time `json:"started_at"`
	LastEventAt time.Time `json:"last_event_at"`
	Branch      string    `json:"branch,omitempty"` // git branch, when the tool logs it
	Client      string    `json:"client,omitempty"` // how the tool was started: cli, claude-vscode…
	Model       string    `json:"model,omitempty"`  // the model of its latest request
	// OutputPrice is that model's list price in USD per million output tokens, when known.
	OutputPrice float64 `json:"output_price,omitempty"`
}

type Done struct {
	Type      string `json:"type"`
	Provider  string `json:"provider"`
	Project   string `json:"project"`
	DurationS int64  `json:"duration_s"`
}

type Error struct {
	Type    string `json:"type"`
	Source  string `json:"source"`
	Message string `json:"message"`
}

// EmptySnapshot returns a valid snapshot with every period present and no usage.
func EmptySnapshot(now time.Time) Snapshot {
	periods := make(map[string]Period, len(PeriodIDs)+1)
	for _, id := range append([]string{Last30}, PeriodIDs...) {
		periods[id] = Period{ByProvider: []ProviderTotal{}, ByProject: []ProjectTotal{}}
	}
	return Snapshot{
		Type:        "snapshot",
		V:           Version,
		GeneratedAt: now,
		Currency:    "USD",
		Scan:        Scan{State: "ready", Progress: 1},
		Periods:     periods,
		Daily:       []Day{},
		Coverage:    Coverage{UnpricedModels: []string{}, Sources: map[string]string{}, Files: map[string]int{}, Skipped: map[string]int{}},
		Limits:      []Limit{},
		Recent:      []RecentSession{},
	}
}
