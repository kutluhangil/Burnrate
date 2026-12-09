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
  "limits": [ Limit, ... ]                             // since 0.6; absent from older cores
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

`Day`: `date` (`YYYY-MM-DD`) and `providers`, a map from provider id to
`{ "cost": number, "tokens": integer, "active_s": integer }`.

Source states: `ok` (read), `partial` (read with skipped records), `missing` (no data on this
machine), `error` (could not read), `disabled` (turned off in settings).

Copilot CLI writes its token counts once per session, in the `session.shutdown` record, so a running
session shows up when it ends; a session killed before that is never counted. Its tokens are priced
at API list prices like every other tool's.

### `Limit`

Subscription limits measured on this machine, without the network: one entry per tool that has a
reading, in the order Claude, Codex, Antigravity, Copilot. A tool without a reading is left out.

```json
{ "id": "codex", "source": "logs", "plan": "plus", "observed_at": "2026-12-02T18:13:12Z", "windows": [
  { "id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 68,
    "resets_at": "2026-12-08T09:00:00Z", "confidence": "measured" } ] }
```

| Field | Meaning |
|---|---|
| `source` | `statusline` (Claude Code's status line, through Burnrate's hook) or `logs` (the tool's own logs) |
| `plan` | The plan the tool names (Codex: `plus`, `go`, …), optional |
| `observed_at` | When the reading was taken |
| `windows[].id` | `session` (up to 6 hours), `weekly`, `monthly`, decided by the window's length, never by the slot the tool used; `m<minutes>` for other lengths; `model:<name>` for a model that ran out |
| `windows[].minutes` | Window length, absent for a per-model exhaustion |
| `windows[].used_percent` | 0–100 |
| `windows[].resets_at` | When the window starts over, or `null` |
| `windows[].confidence` | `measured`, or `stale` once `resets_at` has passed: the reading belongs to a window that has started over |

Where each comes from:

- **Claude**: the status line hook (below) keeps the `rate_limits` Claude Code sends its status line:
  `five_hour` → `session`, `seven_day` → `weekly`. Nothing until the user allows the hook.
- **Codex**: the newest `rate_limits` in a `token_count` record of a rollout from the last 31 days
  that names a window (`primary` or `secondary` with `window_minutes`).
- **Antigravity**: a `QUOTA_EXHAUSTED` reply in a CLI log (`~/.gemini/antigravity*/log/cli-*.log`)
  from the last 8 days: the model at 100 % until its `quotaResetTimeStamp`, then dropped.
- **Copilot**: a `quota_exceeded` error in this calendar month's session events: `monthly` at 100 %
  until the 1st at 00:00 UTC, then dropped. (Copilot CLI does not see what the editor or the web
  spend from the same allowance, so this is the only measured reading it gives.)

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
  is set and would be chained).
- `burnrate-core limits` prints the current `limits` list once.

## Running

`burnrate-core watch --exit-on-eof [--offline] [--no-fx] [--quotas] [--disable codex,gemini,copilot]`

`--offline` turns off every download (price list and exchange rates); `--no-fx` only the rates.
`--quotas` adds `quota` events; without it nothing below the `quota` heading happens.

The apps start the core as a child process with a pipe on standard input; `--exit-on-eof` makes it
save the ledger and exit when the app goes away. Events are written one JSON object per line:
a `snapshot` with `scan.state: "scanning"` first (progress updates follow during a first full
scan), a `ready` snapshot, then `activity`, `done`, `snapshot` (at most every 5 s while logs grow,
at least every 60 s) and `error` events. Disabled providers report `disabled` in `coverage.sources`.

## `activity`

Sent whenever the set of live sessions or their state changes.

```json
{
  "type": "activity",
  "sessions": [
    {
      "provider": "claude",
      "project": "Neural-Vault",
      "state": "working",
      "started_at": "2026-12-03T10:04:12+03:00",
      "last_event_at": "2026-12-03T10:15:02+03:00"
    }
  ]
}
```

`state`: `working` (log grew in the last 8 s) or `idle` (open session, waiting for the user).
Optional `branch` (git branch) and `client` (how the tool was started: `cli`, `claude-vscode`…) appear
when the tool logs them (Claude Code today). Readers that do not know them ignore them.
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

The shared fixture is `core/testdata/snapshot-v1.json`; the Go, Swift and Python tests all decode it.
