# Burnrate — repo rules

Burnrate shows how many tokens Claude Code, Codex and Antigravity used, what that would cost at
API list prices, and how much active time went into them (today, week, month, year, all). A small
pixel character walks in the menu bar while any of them is working. It has five parts:
- `core/`: one Go binary, `burnrate-core`, that parses local logs, prices them, keeps the ledger and
  detects live sessions. It is the only place that knows log formats and prices.
- `app/`: SwiftUI menu bar app for macOS 26. Runs `burnrate-core watch` as a child process and draws.
  `app/Shared` is compiled into both apps. `app/Lite` is Tokenjutsu, the sandboxed App Store edition (`docs/PLAN-lite-appstore.md`).
- `linux/`: GTK 4 / libadwaita app (Python) with a StatusNotifierItem tray. Same child process.
- `windows/`: Wails v3 tray app (Go + plain HTML/CSS/JS in WebView2). Same child process.
- `site/`: bilingual (TR / EN) Vite + React 19 + TypeScript + Tailwind v4 landing page and live
  interactive app tour at `https://burnrate.kutluhangil.dev` (`macmini-server` + Cloudflare Tunnel).

The app was called **UsageAI Bar** until v0.5.0. The current plan is
`docs/PLAN-v0.6.0-quotadeck-dottiles.md` (Turkish): QuotaDeck merges in (measured subscription limits,
Mac monitor, Docker) and every platform moves to the DotTiles design. QuotaDeck's notes live in
`docs/quotadeck/`, its quota fixtures in `core/testdata/quotadeck/`. The original plan and research: `docs/PLAN.md`; the NDJSON contract: `docs/API.md`. The old name lives
on only in the one-time migrations (`core/internal/paths`, `UsageUI/LegacyDefaults.swift`,
`linux/burnrate/legacy.py`, `windows/legacy.go`, the NSIS installer) and in historical docs.

## Layout
- `core/`: Go 1.26+. Allowed third-party modules: `github.com/klauspost/compress` (zstd for Codex
  `.jsonl.zst`) and `modernc.org/sqlite` (pure Go, no CGO; Antigravity databases and the ledger).
  Nothing else without asking.
  - `cmd/burnrate-core`: `watch`, `summary`, `json`, `quota`, `limits`, `statusline`, `version`.
  - `cmd/tokenjutsu-core`: `watch` alone, for Tokenjutsu. Never import `quota`, `docker` or `statusline` there.
  - `internal/model`: the snapshot schema.
  - `internal/sources/{claude,codex,antigravity,gemini,copilot}`, `internal/pricing`, `internal/ledger`,
    `internal/activity`, `internal/report`.
  - `internal/limits`: limits measured on the device (Codex rollouts, Antigravity CLI logs, Copilot
    errors, the status line hook's state, the limits Claude Code saves in `~/.claude.json`); `internal/statusline`: the Claude Code hook and its
    install / uninstall; `internal/quota`: the opt-in network quota; `internal/forecast`: pace of
    each window, plan estimates (`--plan`), the sub-agent burst and the recent sessions, from the
    ledger's 15-minute slots of the last 35 days. `internal/docker`: `burnrate-core docker`,
    read-only docker CLI, grouped by Compose project.
  - `testdata/snapshot-v1.json`: the shared fixture. The Swift and Python tests decode it too.
    `testdata/docker-v1.json`: written by the Go docker test, decoded by the Swift tests.
- `app/`: XcodeGen (`project.yml`). Swift package `Packages/UsageKit`: `UsageCore` (models,
  formatting, `CoreClient`), `UsageTools` (Docker, status line hook, update check; full app only), `DotKit` (the dot
  font), `UsageUI` (panel, dashboard window, sprites, settings, system alerts) and `LiteUI` (Tokenjutsu; its token fight: `Referee` reads the snapshots, `Standings` keeps score, `Fight*` moves, `Puppet` poses the characters, `Arena{Picture,Power,Juice}` paint, `FightMouse` answers clicks (never points or health); `WeekBoss`/`FightBoss`/`BossFigure` the weekly boss (its health is the week's tokens only), `Honours` levels and badges, `WeekReport`/`WeekCard` the shareable week, `LimitWarning` the 90 % notice, `WidgetBrief`/`WidgetFace` what `app/Lite/Widget` shows from the app group's `widget.json`; the first run is `LiteTour`, also "How it works…" in its menus; `AboutPanel` shows the open source licences, `FittedPage` lets tall windows scroll on low screens).
  `Packages/MacMonitor`: `MacVitals` (CPU, memory, Keep Awake; public API, shared with Lite) and `MacMonitor`: read-only Mac readings (CPU, memory, disks, network, processes, GPU, SMC
  temperatures and fans, IOReport power, SMART, health score), the 7-day history and Keep Awake;
  sampled only on demand: dashboard and panel 2 s, menu bar temperature 10 s, alerts/history 5 min.
- `linux/burnrate/`: `model.py`, `board.py` (limit cards, sentences, alerts; no GTK, tested on the Mac),
  `ui/` (DotTiles: `theme.py` CSS, `widgets.py` dot matrix and meters, `window.py`, `preferences.py`,
  `welcome.py`), `tray/sni.py` (ported from Pulse), `tr.json`. Its rules mirror `windows/frontend/app.js`.
- `windows/`: its own Go module; the only third-party module is `github.com/wailsapp/wails/v3`
  (pinned). `frontend/` is embedded as is (no npm, no build step); `frontend/tr.json` serves the
  window and the tray. `build/` holds the manifest, version info and NSIS script.
- `scripts/`: release, icon and string tooling. `licenses.py` writes `licenses/{core,windows}.txt`, the licence
  texts every package ships; run it after changing a Go module (CI runs `--check`).
- `docs/lite/`: Tokenjutsu's App Store texts and pictures (English only). `LiteRenders.rendersScreenshots` draws the pictures: the real
  panel in front of the scenes in `assets/lite-store/`.
- `docs/release-audit/`: the App Store readiness audit of Tokenjutsu (2026-12-31) and the release runbook.

## Commands
| Task | Command |
|---|---|
| Core tests | `cd core && gofmt -l . && go vet ./... && go test -race ./...` |
| Core summary | `cd core && go run ./cmd/burnrate-core summary` |
| Swift tests | `cd app/Packages/UsageKit && swift test` and `cd app/Packages/MacMonitor && swift test` |
| Lint | `cd app && swiftlint lint --strict` |
| Build the app | `cd app && xcodegen generate && xcodebuild -project Burnrate.xcodeproj -scheme Burnrate -configuration Debug -derivedDataPath build/DerivedData -quiet build` |
| Tokenjutsu store package | `scripts/appstore-lite.sh` (archive, checks, signed pkg), then `--upload` |
| Linux tests (Mac, no GTK) | `cd linux && python3 -m unittest discover -s tests` |
| Linux tests + .deb | built on the server's Docker (`docker --context macmini …`), never on Docker Desktop |
| Linux screenshots | `docker --context macmini buildx build -f linux/packaging/Dockerfile --target screenshots --output <dir> .` |
| Windows tests (Mac) | `cd windows && gofmt -l . && go vet ./... && go test ./... && GOOS=windows go vet ./...` |
| Windows build | `scripts/build-windows.sh <version>` → `dist/windows/` (zip + NSIS installer per arch) |
| Website build & E2E | `cd site && npm run build && npx playwright test` |
| Website deploy | `./scripts/site-deploy.sh` (`docker --context macmini`, `burnrate-site` tunnel) |

## Rules
- Logs are opened read-only (SQLite `mode=ro`). Read only usage counters, model, timestamps, `cwd`,
  session ids and limit readings; never prompt or response text (so never Antigravity's
  `history.jsonl`). Never touch credentials (`oauth_creds.json`, `auth.json`).
  `~/.claude.json` also holds the account and settings: decode only `cachedUsageUtilization`'s time,
  percentages and resets, and never log, keep or show anything else from it.
- Tokenjutsu links only `UsageCore`, `LiteUI`, `DotKit` and `MacVitals`: public API, no tool logos and not the full
  app's mascot (its own pixel characters are in `LiteUI/ToolCharacter.swift`), no
  network beyond prices and rates, folders only through the user's own choice. `scripts/appstore-lite.sh` checks it.
- `~/.claude/settings.json` is written in one case only: the user clicks Allow for the Claude limits
  status line hook. Back the file up first, keep any existing `statusLine` command running behind
  ours, change nothing else, and make Undo restore it exactly. The hook keeps only `rate_limits`
  (and the allow-listed counters), never cwd, session id, transcript path or model.
- No data leaves the machine. The network requests are the daily `models.dev` price catalog and the
  daily frankfurter.dev exchange rates (both can be turned off), the manual click-only GitHub Releases
  update check in Settings, and, only when the user turns on subscription limits, the read-only quota
  calls: the saved Claude Code / Codex sign-in sent to api.anthropic.com / chatgpt.com, never
  refreshed or written, and `agy /usage` only when a Google sign-in is saved. Since 0.6.0 limits are
  measured on the device by default (status line hook, Codex and Antigravity logs); the network
  calls are the opt-in "Live quota over the network", off by default.
- Docker is read through the `docker` CLI with read-only commands only (`info`, `ps`,
  `stats --no-stream`, `system df`); never start, stop or remove anything.
- The Mac monitor (macOS only, Swift, `app/Packages/MacMonitor`) may use IOKit, AppleSMC, the HID
  event system and IOReport, read-only, no root and no helper. No fan control. An unreadable sensor
  shows as missing, never estimated. The Go core stays `CGO_ENABLED=0`.
- Design language since 0.6.0: DotTiles. Sand panel (`#efe4d4`) with blurred teal, pink,
  yellow-green and orange blooms; black glass tiles (84 %) with white ink; dot-matrix numerals that
  count up (static under Reduce Motion); providers told apart by their logo (tabs, limit tiles, tables) or a colour dot. One theme, no dark
  variant. Languages: English (default) and Turkish.
- The panel has tabs: Overview, then Claude, Codex and Antigravity pages (`PanelTabs`, `ProviderPage`).
  It opens on the working tool's page unless "Open on the tool at work" is off.
- Overview's boxes follow `Preferences.panelOrder` / `hiddenTiles` (`PanelTile`), arranged in Settings › Layout; `showMac`/`showDocker`/`showProjects`/`showCoverage` are views of `hiddenTiles`. Docker starts hidden.
- Keep Awake (macOS only) is the coffee cup in the panel header and the dashboard (`KeepAwakeButton`), one `KeepAwake` shared by both; off at launch, released on quit.
- `PanelColumn` keeps header and tabs at the top, the footer at the bottom and scrolls the page past `panelMaxHeight`; `PanelWindow` pins the top edge and animates only the bottom edge when the page height changes (the opening plays once per click).
- The ledger is the only copy of days whose logs are gone: save through `ledger.Save` (sync, `.bak`), and never
  overwrite a file that cannot be read (it is set aside as `.unused`).
- Nothing in the fight may flash more than three times a second over a quarter of the scene (`FlickerTests`, WCAG 2.3.1).
- Unknown prices stay unknown: count the tokens, report them as unpriced, never price them as zero.
- "All" means the available logs plus the ledger, never "lifetime".
- Change the schema in `core/internal/model`, `UsageCore/Snapshot.swift`, `linux/burnrate/model.py`,
  `docs/API.md` and `core/testdata/snapshot-v1.json` together. Bump `v` on breaking changes.
- The menu bar sprite runs a timer only while a session is working; idle CPU must stay near zero.
- The macOS app is not sandboxed (it reads `~/.claude`, `~/.codex`, `~/.gemini` and spawns the core).
  It ships outside the App Store, signed with Developer ID and notarized by `scripts/release-macos.sh`.
  The App Store edition is the separate Tokenjutsu.
- The menu bar mascot is Kutluhan's choice (2026-12-08): Lottie clips in `assets/lottie/`, baked to
  sprite strips for all three platforms by `scripts/bake-lottie.mjs`. Change clips there and re-bake;
  do not hand-edit the PNG strips. Tool logos: `UsageUI/Resources/logo-*.png` (credits in `licenses/README.md`).
- Commit and push finished, tested work without asking (Kutluhan's global rule), with no AI attribution.
