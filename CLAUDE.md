# UsageAI-Bar — repo rules

UsageAI-Bar shows how many tokens Claude Code, Codex and Antigravity used, what that would cost at
API list prices, and how much active time went into them (today, week, month, year, all). A small
pixel character walks in the menu bar while any of them is working. It has three parts:
- `core/`: one Go binary, `usageai-core`, that parses local logs, prices them, keeps the ledger and
  detects live sessions. It is the only place that knows log formats and prices.
- `app/`: SwiftUI menu bar app for macOS 26. Runs `usageai-core watch` as a child process and draws.
- `linux/`: GTK 4 / libadwaita app (Python) with a StatusNotifierItem tray. Same child process.

The plan is in `docs/PLAN.md` (Turkish), the NDJSON contract in `docs/API.md`.

## Layout
- `core/`: Go 1.26+. Allowed third-party modules: `github.com/klauspost/compress` (zstd for Codex
  `.jsonl.zst`) and `modernc.org/sqlite` (pure Go, no CGO; Antigravity databases and the ledger).
  Nothing else without asking.
  - `cmd/usageai-core`: `watch`, `summary`, `json`, `version`.
  - `internal/model`: the snapshot schema.
  - `internal/sources/{claude,codex,antigravity,gemini}`, `internal/pricing`, `internal/ledger`,
    `internal/activity`, `internal/report`.
  - `testdata/snapshot-v1.json`: the shared fixture. The Swift and Python tests decode it too.
- `app/`: XcodeGen (`project.yml`). Swift package `Packages/UsageKit`: `UsageCore` (models,
  formatting) and `UsageUI` (panel, sprites, settings).
- `linux/usageai_bar/`: `model.py`, later `ui/`, `tray/sni.py` (ported from Pulse), `tr.json`.
- `scripts/`: release, icon and string tooling.

## Commands
| Task | Command |
|---|---|
| Core tests | `cd core && gofmt -l . && go vet ./... && go test -race ./...` |
| Core summary | `cd core && go run ./cmd/usageai-core summary` |
| Swift tests | `cd app/Packages/UsageKit && swift test` |
| Lint | `cd app && swiftlint lint --strict` |
| Build the app | `cd app && xcodegen generate && xcodebuild -project UsageAIBar.xcodeproj -scheme UsageAIBar -configuration Debug -derivedDataPath build/DerivedData -quiet build` |
| Linux tests (Mac, no GTK) | `cd linux && python3 -m unittest discover -s tests` |
| Linux tests + .deb | built on the server's Docker (`docker --context macmini …`), never on Docker Desktop |

## Rules
- Logs are opened read-only (SQLite `mode=ro`). Read only usage counters, model, timestamps, `cwd`
  and session ids; never prompt or response text. Never touch credentials (`oauth_creds.json`,
  `auth.json`) or `~/.claude/settings.json`.
- No data leaves the machine. The only network request is the daily `models.dev` price catalog, and
  it can be turned off.
- Unknown prices stay unknown: count the tokens, report them as unpriced, never price them as zero.
- "All" means the available logs plus the ledger, never "lifetime".
- Change the schema in `core/internal/model`, `UsageCore/Snapshot.swift`, `linux/usageai_bar/model.py`,
  `docs/API.md` and `core/testdata/snapshot-v1.json` together. Bump `v` on breaking changes.
- The menu bar sprite runs a timer only while a session is working; idle CPU must stay near zero.
- The macOS app is not sandboxed (it reads `~/.claude`, `~/.codex`, `~/.gemini` and spawns the core).
- Do not reuse Anthropic's Clawd or any provider logo; providers are shown by colour only.
- Commit or push only when Kutluhan explicitly asks, with no AI attribution.
