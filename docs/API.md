# burnrate-core NDJSON contract (v1)

`burnrate-core watch` writes one JSON object per line to stdout. The apps run it as a child process,
read lines, and restart it with exponential backoff if it exits. Every object has a `type`.
`burnrate-core json` prints a single `snapshot` object and exits.

Times are RFC 3339 with offset. Money is USD at API list prices. Days and periods use the local
time zone; the week starts on Monday.

## `snapshot`

Sent at start-up (after the first scan), whenever totals change, and at least once a minute.

```jsonc
{
  "type": "snapshot",
  "v": 1,
  "generated_at": "2026-12-03T10:15:00+03:00",
  "currency": "USD",
  "scan": { "state": "ready", "progress": 1.0 },      // "scanning" during the first scan
  "periods": {
    "today": Period, "week": Period, "month": Period, "year": Period, "all": Period,
    "last30": Period                                   // rolling 30 days, today included
  },
  "daily": [ Day, ... ],                               // oldest first, every day with usage
  "coverage": {
    "unpriced_models": ["some-model"],
    "sources": { "claude": "ok", "codex": "ok", "antigravity": "partial", "gemini": "missing", "copilot": "ok" },
    "files": { "claude": 835, "codex": 68, "antigravity": 702, "gemini": 0, "copilot": 3 },     // log files found
    "skipped": { "claude": 0, "codex": 0, "antigravity": 0, "gemini": 0, "copilot": 0 }        // unreadable lines
  },
  "fx": { "date": "2026-12-03", "rates": { "EUR": 0.92362, "TRY": 50.883 } },  // optional
  "limits": [ Limit, ... ],                            // since 0.6; absent from older cores
  "burst": { ... },                                    // since 0.6; optional
  "recent_sessions": [ RecentSession, ... ],           // since 0.6; absent from older cores
  "hourly": { ... }                                    // since 0.7; optional
}
```

`fx` holds units of each currency per US dollar (ECB reference rates from frankfurter.dev,
refreshed at most daily, cached). It is absent until rates were downloaded once. Costs stay in
USD; the apps multiply for display only.

`Period`:

| Field | Type | Meaning |
|---|---|---|
| `start` | string (date) | First day of the period, `null` for `all` |
| `cost` | number | Estimated cost of priced usage |
| `unpriced_tokens` | integer | Tokens of models without a known price (not in `cost`) |
| `tokens` | Tokens | Token buckets |
| `active_s` | integer | Active seconds (gaps ≤ 5 min inside a session), overlapping sessions merged |
| `sessions` | integer | Sessions with usage in the period |
| `by_provider` | ProviderTotal[] | Sorted by cost, then tokens |
| `by_project` | ProjectTotal[] | Top 8 project folders by cost, then tokens |
| `forecast` | number, optional | `month` only: `cost` carried to the month's end at the pace so far; absent before the third day or without a cost |

`Tokens`: `input`, `output`, `cache_read`, `cache_write`, `reasoning`, `total` (integers).
`total = input + output + cache_read + cache_write`. `reasoning` is a subset of `output`.

`ProviderTotal`: `id` (`claude` · `codex` · `antigravity` · `gemini` · `copilot`), `cost`, `unpriced_tokens`,
`tokens`, `active_s` (provider's own sessions merged), `sessions`, `share` (0…1 of the period's
cost, or of tokens when the period cost is 0), `top_model` (string or `null`).

`ProjectTotal`: `name` (folder name of the session's working directory, `~` for the home folder
itself), `cost`, `unpriced_tokens`, `tokens` (integer total), `providers` (ids, sorted). Antigravity
takes the workspace of its conversation store; a sub-agent counts toward the conversation that
started it, for projects and sessions alike. Ledgers kept before v0.2 are filled in once from the
logs still on disk.

`Day`: `date` (`YYYY-MM-DD`), `active_s` (since 0.7; the tools' overlapping minutes merged) and
`providers`, a map from provider id to `{ "cost": number, "tokens": integer, "active_s": integer }`,
where each tool's time is its own.

Source states: `ok` (read), `partial` (read with skipped records), `missing` (no data on this
machine), `error` (could not read), `disabled` (turned off in settings).

Copilot CLI writes its token counts once per session, in the `session.shutdown` record, so a running
session shows up when it ends; a session killed before that is never counted. Its tokens are priced
at API list prices like every other tool's.

### `Limit`

Subscription limits measured on this machine, without the network: one entry per tool that has a
reading, in the order Claude, Codex, Antigravity, Copilot. A tool without a reading is left out.
Plan estimates (`source: "plan"`, below) follow, so a tool can appear twice.

```json
{ "id": "codex", "source": "logs", "plan": "plus", "observed_at": "2026-12-02T18:13:12Z", "windows": [
  { "id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 68,
    "resets_at": "2026-12-08T09:00:00Z", "confidence": "measured" } ] }
```

| Field | Meaning |
|---|---|
| `source` | `statusline` (Claude Code's status line, through Burnrate's hook), `cache` (the last limits Claude Code saved for itself), `logs` (the tool's own logs) or `plan` (an estimate from the plan the user picked) |
| `plan` | The plan the tool names (Codex: `plus`, `go`, …) or the user picked, optional |
| `observed_at` | When the reading was taken |
| `windows[].id` | `session` (up to 6 hours), `weekly`, `monthly`, decided by the window's length, never by the slot the tool used; `m<minutes>` for other lengths; `model:<name>` for a model that ran out |
| `windows[].minutes` | Window length, absent for a per-model exhaustion |
| `windows[].used_percent` | 0–100 for a reading; a plan estimate can pass 100 (capped at 999) |
| `windows[].resets_at` | When the window starts over, or `null` (a rolling window) |
| `windows[].confidence` | `measured`; `stale` once `resets_at` has passed (the reading belongs to a window that has started over); `derived` for a plan estimate |
| `windows[].pace` | Optional projection: `{ "projected_percent": number, "risk": "healthy"\|"at_risk"\|"over", "exhausts_at": time\|null }` |
| `windows[].spend` | Optional, newest first, up to 4: `{ "start": time, "end": time, "cost": number, "tokens": int, "unpriced_tokens": int }` for the running window and the ones before it, laid end to end back from `resets_at`, priced at API rates from this machine's logs. Only windows with `minutes` and `resets_at` that began within the kept recent usage (35 days) |
| `quota_spend` | Optional: `[{ "provider": string, "window": string, "spend": [...] }]`, the same `spend` for the windows of the last network quota round (`quota` event) whose length the id gives (`session`, `*-5h`: 5 h; `weekly`, `weekly_*`, `*-weekly`: 7 days). Absent until a quota round has run |

Where each comes from:

- **Claude**: the status line hook (below) keeps the `rate_limits` Claude Code sends its status line:
  `five_hour` → `session`, `seven_day` → `weekly`. Without the hook, `cachedUsageUtilization` in
  Claude Code's own state file (`$CLAUDE_CONFIG_DIR/.claude.json`, else `~/.claude.json`; the
  `BURNRATE_CLAUDE_CONFIG` variable names another file) gives the same windows as of Claude Code's last
  check. With both, the newer reading counts and the other adds only windows it lacks. That file
  also holds the account and settings: only the percentages, resets and the time of the check are
  decoded, and nothing else is kept. A window without a reset is dropped once its length has passed.
- **Codex**: the newest `rate_limits` in a `token_count` record of a rollout from the last 31 days
  that names a window (`primary` or `secondary` with `window_minutes`).
- **Antigravity**: a `QUOTA_EXHAUSTED` reply in a CLI log (`~/.gemini/antigravity*/log/cli-*.log`)
  from the last 8 days: the model at 100 % until its `quotaResetTimeStamp`, then dropped.
- **Copilot**: a `quota_exceeded` error in this calendar month's session events: `monthly` at 100 %
  until the 1st at 00:00 UTC, then dropped. (Copilot CLI does not see what the editor or the web
  spend from the same allowance, so this is the only measured reading it gives.)

**Pace.** Where a window is heading by its reset, never a reading. The reading fixes the
window's ceiling (what was spent in the window when it was taken ÷ its percentage, in API dollars,
or in tokens when part of it has no price); the projection walks to the reset (or one window
length for a rolling window, where old usage falls off) in 48 steps. Windows up to 6 hours follow
the recent burn rate (a weighted mean of the last four hours, recent slots weighing most); longer
ones follow the user's own hour-of-week profile once two weeks of history exist, scaled by how
heavily this window has run against it. The peak is reported: under 90 % `healthy`, up to 100 %
`at_risk`, beyond `over`, with `exhausts_at` when it would reach 100 %. No pace for a reading
under 5 %, older than 30 minutes, `stale`, without a length, or with nothing counted against it.

**Plan estimates.** Only for a tool the user named a plan for (`--plan`). Seeds, in API dollars:
Claude Pro $5 a session (5 hours) and $35 a week, Max 5x and Max 20x five and twenty times that
(Anthropic publishes only the scaling); Copilot one credit = $0.01 a calendar month, resetting on
the 1st at 00:00 UTC: Pro 1500, Pro+ 7000, Max 20000, Business 1900, Enterprise 3900. A window
the tool measures is left out. A measured window between 15 % and 99 % corrects the seeds of the
others by the ratio of the ceiling it implies (kept only between 0.1× and 10×); eight days of
history (35 for a window longer than a day) raise a rolling seed to the 90th percentile of fully covered window sums, never lower it.
A window whose spending is not fully priced is left out. Always `derived`.

### `burst`

Optional: the last hour of one tool's sub-agent work (Claude Code sidechains) when it is at least
4× the user's own median agent hour (hours without agent work left out, at least 6 of them, the
current hour not among them) and at least 200 000 tokens. Main-thread work is never reported.

```json
{ "provider": "claude", "since": "2026-12-03T09:14:40+03:00", "tokens": 2400000, "cost": 3.62,
  "unpriced_tokens": 0, "factor": 6.5 }
```

### `recent_sessions`

The 20 most recently active sessions of the last 35 days, newest first: `provider`, `project`
(optional), `model` (the one with the most tokens, optional), `started_at`, `last_at`, `tokens`,
`cost`, `unpriced_tokens`. Session ids are not included. Ledgers kept before v0.6 fill these, and
the recent usage paces are computed from, once from the logs still on disk.

### `hourly`

The last 24 clock hours in local time, the running one included, oldest first; hours without usage
are left out. `typical_cost` and `typical_tokens` are the medians over every hour with usage in the
kept 35 days, so an app can say whether an hour is quiet or busy for this user. Only the macOS Lite
app reads it.

```json
{ "typical_cost": 6.2, "typical_tokens": 9800000,
  "hours": [ { "start": "2026-12-03T10:00:00+03:00", "cost": 6.1, "unpriced_tokens": 0, "tokens": 8200000 } ] }
```

## The Claude Code status line hook

`burnrate-core statusline` with no argument is the hook: Claude Code runs it as its status line
command and pipes it a JSON payload. It keeps the `rate_limits` windows it knows (in
`statusline.json` in the data folder; a window the payload leaves out keeps its last reading) and
nothing else: no cwd, session id, transcript path or model. Then it runs the command the user had
before with the same input and passes its output through, so their own status line keeps working.

- `burnrate-core statusline install` (only after the user clicks Allow): backs up
  `settings.json` (in `$CLAUDE_CONFIG_DIR`, else `~/.claude`), sets only its `statusLine` key to the
  hook and records the previous value.
- `burnrate-core statusline uninstall`: if `settings.json` is still exactly what install wrote, the
  backup comes back byte for byte; otherwise only `statusLine` is put back, and only if it is still
  the hook. The kept readings are deleted.
- `burnrate-core statusline status`, and both commands above, print:
  `{ "installed": bool, "settings": path, "chained": bool, "other_command": bool, "reading_at": time|null }`
  (`chained`: the user's previous command runs behind the hook; `other_command`: another status line
  is set and would be chained). The hook runs the previous command only while Claude Code's status
  line is still the hook, and marks it with `BURNRATE_STATUSLINE_CHAIN=1`; a hook started under that
  mark does not chain again, so a tool that takes the line back and runs Burnrate as its own next
  command cannot start a loop.
- `burnrate-core limits` prints the current `limits` list once.
- `burnrate-core docker` prints Docker's state once (see `docker` below).

## Running

`burnrate-core watch --exit-on-eof [--offline] [--no-fx] [--quotas] [--disable codex,gemini,copilot] [--plan claude=max-5x,copilot=pro]`

`--offline` turns off every download (price list and exchange rates); `--no-fx` only the rates.
`--quotas` adds `quota` events; without it nothing below the `quota` heading happens. `--plan`
adds plan estimates: `claude=pro|max-5x|max-20x`, `copilot=pro|pro-plus|max|business|enterprise`.

The apps start the core as a child process with a pipe on standard input; `--exit-on-eof` makes it
save the ledger and exit when the app goes away. Events are written one JSON object per line:
a `snapshot` with `scan.state: "scanning"` first (progress updates follow during a first full
scan), a `ready` snapshot, then `activity`, `done`, `snapshot` (at most every 5 s while logs grow,
at least every 60 s) and `error` events. Disabled providers report `disabled` in `coverage.sources`.
Prices and exchange rates are refreshed beside the scan, so a slow or missing network never holds a
snapshot back; until a download succeeds the saved or built-in prices apply. An event that cannot be
written as JSON is replaced by an `error` with `"source": "event"`.

## `activity`

Sent whenever the set of live sessions or their state changes, or the number of sub-agents at work.

```json
{
  "type": "activity",
  "sessions": [
    {
      "provider": "claude",
      "project": "Neural-Vault",
      "state": "working",
      "started_at": "2026-12-03T10:04:12+03:00",
      "last_event_at": "2026-12-03T10:15:02+03:00",
      "model": "claude-opus-5-5",
      "output_price": 20
    }
  ],
  "agents": { "claude": 2 }
}
```

`state`: `working` (log grew in the last 8 s) or `idle` (open session, waiting for the user).
Optional `branch` (git branch) and `client` (how the tool was started: `cli`, `claude-vscode`…) appear
when the tool logs them (Claude Code today). Readers that do not know them ignore them.
Since 0.7, optional: `model` (of the session's latest request) with `output_price` (its list price in
USD per million output tokens, when known), and `agents`, the sub-agents at work by provider: logs of
Claude Code sidechains, Codex sub-agent threads and Antigravity child conversations that grew in the
last 30 s and have not ended. Only the macOS Lite app reads them.
An empty list means nothing is running.

## `done`

A turn finished. The apps play the completion hop and, if enabled, a sound.

```json
{ "type": "done", "provider": "claude", "project": "Neural-Vault", "duration_s": 690 }
```

## `error`

Non-fatal problem worth showing in settings.

```json
{ "type": "error", "source": "antigravity", "message": "2 databases could not be read" }
```

## `quota`

Live subscription limits over the network, only with `--quotas` (the apps pass it when the user turns
on "Live quota over the network", off by default; the measured `limits` above need no network). Sent a
few seconds after start, then every 15 minutes; hourly while a service answers 429. A provider that
could not be read keeps its last windows in the event, with its `state` saying why.

```json
{ "type": "quota", "fetched_at": "2026-12-03T15:00:00Z", "providers": [
  { "id": "claude", "state": "ok", "plan": "pro", "windows": [
    { "id": "session", "label": "5-hour session", "used_percent": 12.5, "resets_at": "2026-12-03T21:10:00Z" },
    { "id": "weekly", "label": "Week, all models", "used_percent": 86.9, "resets_at": "2026-12-08T09:00:00Z" } ] },
  { "id": "codex", "state": "ok", "plan": "go", "windows": [
    { "id": "monthly", "label": "Month", "used_percent": 0, "resets_at": "2027-01-02T16:23:15Z" } ] },
  { "id": "antigravity", "state": "missing", "windows": [] } ] }
```

- `state`: `ok`, `missing` (not signed in here, or no CLI), `expired` (the stored sign-in has
  expired; it is never renewed here), `limited` (429), `error`.
- Window ids the apps translate: `session`, `weekly`, `weekly_opus`, `weekly_sonnet`, `monthly`,
  `gemini-5h`, `gemini-weekly`, `3p-5h`, `3p-weekly`; any other shows `label`. `resets_at` may be null.
- Where it comes from, read-only: Claude Code's sign-in (macOS Keychain item
  `Claude Code-credentials`, else `.credentials.json` in the Claude config folder) sent only to
  `api.anthropic.com/api/oauth/usage`; Codex's `auth.json` sent only to
  `chatgpt.com/backend-api/wham/usage`; Antigravity through `agy -p /usage --output-format json`,
  run only when a Google sign-in is saved in `~/.gemini` and never again after it fails once.
- `burnrate-core quota` prints one report and exits.

## `docker`

`burnrate-core docker` prints one report and exits. It runs only read-only docker commands: `info`,
`ps -a`, `stats --no-stream` (only when a container is running; it measures for about a second) and
`system df`, each with `--format '{{json .}}'`. Nothing is started, stopped or removed.

```json
{"type": "docker", "read_at": "2026-12-09T21:00:00Z", "state": "running", "server_version": "29.0.0",
 "containers": [{"id": "b2c3d4e5f6a1", "name": "shop-web-1", "image": "shop-web", "state": "running",
   "status": "Up 2 minutes (unhealthy)", "health": "unhealthy", "compose_project": "shop",
   "ports": "127.0.0.1:3000->3000/tcp", "cpu_percent": 112.4, "memory_bytes": 503316480,
   "memory_limit_bytes": 16675210527}],
 "projects": [{"name": "shop", "containers": 2, "running": 2, "unhealthy": 1},
   {"name": "", "containers": 2, "running": 1, "unhealthy": 0}],
 "disk": [{"kind": "Images", "total": 9, "active": 0, "size_bytes": 8515000000, "reclaimable_bytes": 8515000000}]}
```

- `state`: `running`, `not_running` (the CLI or Docker Desktop is installed but the daemon does not
  answer; the lists are empty) or `not_installed`.
- `health` is missing without a health check; `compose_project` is missing outside Compose.
- `cpu_percent` (share of one core), `memory_bytes` and `memory_limit_bytes` exist only for running
  containers that `docker stats` reported.
- `projects` groups containers by Compose project, named projects first by name; containers outside
  Compose are the entry with `name: ""`.
- The fixture is `core/testdata/docker-v1.json`; the Go test writes it and the Swift tests decode it.

The shared fixture is `core/testdata/snapshot-v1.json`; the Go, Swift and Python tests all decode it.
