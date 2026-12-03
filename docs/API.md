# usageai-core NDJSON contract (v1)

`usageai-core watch` writes one JSON object per line to stdout. The apps run it as a child process,
read lines, and restart it with exponential backoff if it exits. Every object has a `type`.
`usageai-core json` prints a single `snapshot` object and exits.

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
    "sources": { "claude": "ok", "codex": "ok", "antigravity": "partial", "gemini": "missing" },
    "files": { "claude": 835, "codex": 68, "antigravity": 702, "gemini": 0 },     // log files found
    "skipped": { "claude": 0, "codex": 0, "antigravity": 0, "gemini": 0 }        // unreadable lines
  },
  "fx": { "date": "2026-12-03", "rates": { "EUR": 0.92362, "TRY": 50.883 } }   // optional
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

`Tokens`: `input`, `output`, `cache_read`, `cache_write`, `reasoning`, `total` (integers).
`total = input + output + cache_read + cache_write`. `reasoning` is a subset of `output`.

`ProviderTotal`: `id` (`claude` · `codex` · `antigravity` · `gemini`), `cost`, `unpriced_tokens`,
`tokens`, `active_s` (provider's own sessions merged), `sessions`, `share` (0…1 of the period's
cost, or of tokens when the period cost is 0), `top_model` (string or `null`).

`ProjectTotal`: `name` (folder name of the session's working directory), `cost`,
`unpriced_tokens`, `tokens` (integer total), `providers` (ids, sorted). Antigravity logs carry no
working directory, so its usage is not in projects. Ledgers kept before v0.2 are filled in once
from the logs still on disk.

`Day`: `date` (`YYYY-MM-DD`) and `providers`, a map from provider id to
`{ "cost": number, "tokens": integer, "active_s": integer }`.

Source states: `ok` (read), `partial` (read with skipped records), `missing` (no data on this
machine), `error` (could not read), `disabled` (turned off in settings).

## Running

`usageai-core watch --exit-on-eof [--offline] [--no-fx] [--disable codex,gemini]`

`--offline` turns off every download (price list and exchange rates); `--no-fx` only the rates.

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

The shared fixture is `core/testdata/snapshot-v1.json`; the Go, Swift and Python tests all decode it.
