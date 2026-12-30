<div align="center">

<img src="docs/media/hero.svg" width="100%" alt="Burnrate: tokens, API-equivalent cost and active time for Claude Code, Codex, Antigravity and Gemini CLI in the menu bar">

[![Website](https://img.shields.io/badge/site-burnrate.kutluhangil.dev-d97757?style=for-the-badge&labelColor=0e0b09)](https://burnrate.kutluhangil.dev)
[![macOS 26](https://img.shields.io/badge/macOS-26-d97757?style=for-the-badge&labelColor=0e0b09&logo=apple&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Linux](https://img.shields.io/badge/Linux-GTK%204%20tray-7a8cff?style=for-the-badge&labelColor=0e0b09&logo=linux&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Windows 11](https://img.shields.io/badge/Windows%2011-tray-7a8cff?style=for-the-badge&labelColor=0e0b09&logo=windows11&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Go core](https://img.shields.io/badge/core-Go-5fbf7a?style=for-the-badge&labelColor=0e0b09&logo=go&logoColor=white)](core)
[![License](https://img.shields.io/badge/license-MIT-d97757?style=for-the-badge&labelColor=0e0b09)](LICENSE)

*A small menu bar meter for AI coding tools: tokens, what they would cost at API list prices, the time spent and how close each subscription limit is.*<br>
*It reads the logs already on your disk, so it needs no account and no key, and everything that goes online can be turned off.*<br>
**[Interactive live tour & downloads → burnrate.kutluhangil.dev](https://burnrate.kutluhangil.dev/en/)**

<table>
<tr>
<td><img src="docs/media/panel.png" width="250" alt="The Overview tab: dot-matrix cost, one limit tile each for Claude, Codex and Antigravity, tokens, active time, spend, tools, sessions and the Mac in one row of three"></td>
<td><img src="docs/media/panel-claude.png" width="250" alt="Claude's tab: its 5-hour and weekly limits with pace, reset times and the spend of past windows"></td>
<td><img src="docs/media/settings-layout.png" width="250" alt="Settings, Layout tab: the overview boxes arranged like a home screen, with hidden boxes on a shelf"></td>
</tr>
<tr>
<td align="center"><sub>Overview</sub></td>
<td align="center"><sub>A tool's own tab</sub></td>
<td align="center"><sub>Arrange the boxes</sub></td>
</tr>
</table>

</div>

<img src="docs/media/divider.svg" width="100%" alt="">

## What would my AI coding cost at API prices?

Subscriptions hide the meter. Claude Code, Codex, Antigravity and Gemini CLI each write session logs
with exact token counts, but nothing adds them up. Burnrate does: it reads those logs, prices every
request at the model's public API rate (input, output, cache reads and cache writes, with long-context
tiers), and shows the total for today, this week, this month, this year and all the history it has.

The panel also shows active time (minutes with activity; pauses of up to five minutes inside a session
count), the sessions, a chart of the last two weeks or months, and how much of each subscription
window (Claude's 5 hours and week, Codex's windows, Antigravity's model limits) is used, measured on
this Mac. If you enter what you pay per month, it shows how many times your plan paid for itself.

The panel has an Overview tab and one tab per tool, marked by the tool's logo; it opens on the tool at
work. Overview's boxes are yours to arrange in Settings › Layout: drag them like icons on a home
screen, or put Projects, Docker and log coverage back on the panel. A Dashboard window holds the
detail: every period, the Mac's sensors and history, and Docker.

While a tool is working, a small Claude character works in the menu bar (with optional status words
and a turn timer) and falls asleep when nothing runs. A sound can mark the end of a turn.

> Unknown prices stay unknown. A model that is not in the price list is counted in tokens and marked
> with a `+`; it is never priced as zero.

<img src="docs/media/divider.svg" width="100%" alt="">

## Features

| | |
|---|---|
| **Three platforms** | A SwiftUI menu bar app on macOS 26, a GTK 4 tray app on Linux, a Wails tray app on Windows 11. The same Go core runs under all three. All three share the DotTiles panel shown here: Overview tiles in your order, a tab per tool, the same Settings pages. The Dashboard window and the Mac monitor are macOS only. |
| **Four tools** | Claude Code, Codex, Google Antigravity and Gemini CLI, each found automatically and switchable off. |
| **Five periods** | Today, Week (from Monday), Month, Year and All. The panel opens on the one you choose. |
| **API-equivalent cost** | Input, output, cache reads, 5-minute and 1-hour cache writes, and long-context tiers, per model, in dot-matrix numerals that count up. |
| **Fresh prices** | A built-in catalog of 92 models, refreshed once a day from [models.dev](https://models.dev). The refresh can be turned off. |
| **Limits, measured here** | Claude's 5-hour and weekly use from Claude Code's own saved reading, kept fresher by its status line (one click to allow, undone exactly), Codex's windows from its rollout logs, Antigravity's model limits from its CLI logs. One tile per tool on Overview, counted as used. |
| **Pace** | Each window's projected use at reset, when it would run out, and the spend of past windows, from a 35-day ledger of 15-minute slots. |
| **Live quota (opt-in)** | Off by default: asks api.anthropic.com, chatgpt.com and `agy /usage` every 15 minutes with the saved sign-in, read-only. |
| **Tabs** | Overview, then Claude, Codex and Antigravity, each marked by its logo with a dock-style hover and a name bubble. |
| **Layout** | Arrange and hide Overview's boxes in Settings › Layout; Docker, Projects and log coverage start hidden. |
| **Mac monitor** | CPU, GPU, memory, disk, network, power and fan, with sensor averages and Finder-style free space. Read-only: no root, no helper, no fan control. |
| **Docker** | Containers, Compose projects and disk use through read-only `docker` commands. Off until you add it. |
| **Dashboard** | A window with Overview, AI (periods, tools, projects, recent sessions, export), Mac (sensors, processes, 7-day history) and Docker tabs. |
| **Keep Awake** | macOS: click the coffee cup in the panel's header (or in the Dashboard) and the Mac stops going to sleep while idle, like `caffeinate -i`; click again, or quit, to let it sleep. The display can still sleep. |
| **History that survives** | A ledger keeps daily totals, so the numbers stay when old logs are pruned. |
| **Live sessions** | What is working, with tool, project and time; a small terminal in the header types the panel's own numbers. |
| **USD, EUR or TRY** | Daily rates from [frankfurter.dev](https://frankfurter.dev) (European Central Bank), or a rate you type in. |
| **Budgets and alerts** | A daily and a monthly limit, a month-end forecast, and system alerts for heat, low disk and limits. |
| **Export** | The daily totals as CSV (`date,tool,cost_usd,tokens,active_minutes`) or the whole snapshot as JSON. |
| **English and Turkish** | Follows the system language, or pick one in Settings. |
| **Check for updates** | Manual click-only check against GitHub Releases in Settings. Never checks in the background. |
| **Idle means idle** | The menu bar animation runs only while a session works; readings are sampled only while something shows them. |

<img src="docs/media/divider.svg" width="100%" alt="">

## Honest numbers, by rule

| Rule | Why |
|---|---|
| Logs are opened read-only (SQLite `mode=ro`). | A meter must never change what it measures. |
| Only token counts, model names, timestamps, folder names and session ids are read. | Prompts and replies are never parsed, stored or shown. |
| From `~/.claude.json` only the saved limit percentages, their reset times and the time of that reading are taken. | Claude Code keeps the account and settings in the same file; they are nobody else's business. |
| Credentials are never opened unless you turn on Live quota. | Token counts and most limits are already in the logs. |
| `~/.claude/settings.json` is written only after you click Allow for the limits status line: backed up first, any existing status line keeps running behind ours, and Undo restores it exactly. The hook keeps only the limit readings. | The status line has the freshest reading; the change stays small and reversible. |
| With Live quota on, the saved Claude Code and Codex sign-in is read, never refreshed or written, and sent only to `api.anthropic.com` and `chatgpt.com`. Antigravity is asked through its own CLI (`agy /usage`). | The one feature that has to go online stays opt-in and narrow. |
| The Mac monitor reads sensors without root or a helper; a sensor it cannot read shows as missing. Docker is read with `info`, `ps`, `stats --no-stream` and `system df` only. | A meter never changes the machine it watches. |
| The other network requests are the daily models.dev price list, the daily frankfurter.dev rates (both can be turned off), and the click-only GitHub Releases update check. | Usage data never leaves the machine. |
| An unknown model is counted but not priced, and the total gets a `+`. | A zero would understate the cost. |
| Each Claude Code record is counted once, by message and request id. | Streamed replies are written more than once. |
| Codex is counted from per-turn usage; a repeated event with the same running total is skipped. | Codex logs the same `token_count` event several times. |
| Antigravity model aliases are mapped to the public model they bill as. | Effort and routing suffixes are not public ids. |
| Costs are computed when shown, not stored. | A price update corrects history too. |
| "All" means the logs you still have plus the ledger. | It is not a lifetime figure. |
| It is labelled "API equivalent", with a `~`. | It is an estimate at list prices, not a bill. |

<img src="docs/media/divider.svg" width="100%" alt="">

## How it works

One Go binary, `burnrate-core`, knows every log format and every price. All three apps run it as a child
process (`watch --exit-on-eof`) and draw what it streams. When the app quits, the pipe closes and the
core exits.

```mermaid
flowchart LR
    A["~/.claude/projects<br/>*.jsonl"] --> C
    B["$CODEX_HOME/sessions<br/>*.jsonl · *.jsonl.zst"] --> C
    G["~/.gemini/antigravity*/conversations<br/>*.db"] --> C
    H["~/.gemini/tmp/*/chats<br/>session-*.jsonl"] --> C
    P["models.dev prices · frankfurter rates<br/>daily, optional"] --> C
    C["burnrate-core watch"] <--> L[("ledger.gob<br/>daily totals, cursors")]
    S["Claude Code status line<br/>rate_limits only"] --> C
    J["~/.claude.json<br/>saved limits only"] --> C
    D["docker CLI<br/>read-only"] --> C
    C -- "NDJSON: snapshot · activity · done · error · quota" --> M["macOS app<br/>SwiftUI menu bar + Mac monitor"]
    C -- "NDJSON" --> X["Linux app<br/>GTK 4 + tray"]
    C -- "NDJSON" --> W["Windows app<br/>Wails + WebView2 tray"]
```

| Step | What happens |
|---|---|
| Scan | On start, every log is read from its saved cursor; only new bytes are parsed. A first run reads all history once. |
| Watch | Growing files are checked every second, new files every 10 s, untouched files every minute. |
| Live | A log that grew in the last 8 s is *working*; open but quiet for 10 min is *idle*; a finished reply ends a *turn*. |
| Snapshot | Totals per period, tool and model are sent at most every 5 s while logs grow, and every minute anyway so "today" rolls over. |

The event format is documented in [`docs/API.md`](docs/API.md) (contract v1).

### Where the numbers come from

| Tool | Log | Read |
|---|---|---|
| Claude Code | `~/.claude/projects/**/*.jsonl` (or every folder in `CLAUDE_CONFIG_DIR`) | `usage` of each assistant message, `stop_reason`, `cwd` |
| Codex | `$CODEX_HOME/sessions` and `archived_sessions`, plain or zstd | `last_token_usage` of each `token_count` event, model from `turn_context` |
| Antigravity | `~/.gemini/antigravity{,-cli,-ide}/conversations/*.db` | step usage from SQLite rows (protobuf), turn times from the steps table |
| Gemini CLI | `~/.gemini/tmp/<project>/chats/session-*.jsonl` (and older `.json`) | `tokens` of each `gemini` message |

<img src="docs/media/divider.svg" width="100%" alt="">

## The menu bar character

| State | What it does |
|---|---|
| Nothing running | Sleeps on a still frame. No timer runs. |
| A tool is working | Works, animated from baked Lottie clips; optional status words and a live turn timer sit beside it. |
| A turn ends | Plays a sound if you asked for one (every turn, or turns longer than two minutes). |
| Reduce Motion is on | Stays on a still frame. |

The clips live in `assets/lottie/` and are baked to sprite strips for all three platforms by
`scripts/bake-lottie.mjs`. The character can be hidden in Settings › Character.

<img src="docs/media/divider.svg" width="100%" alt="">

## Install

**macOS 26** (Apple silicon and Intel): download `Burnrate-0.6.3.dmg` from
[Releases](https://github.com/kutluhangil/Burnrate/releases) and drag the app to Applications.
It is signed with a Developer ID and notarized by Apple, so it opens with a double-click.

**Linux** (Ubuntu 24.04 or newer, amd64 and arm64): download the `.deb` for your machine and install it.

```sh
sudo apt install ./burnrate_0.6.3_amd64.deb
```

**Arch Linux and Arch Linux ARM** (x86_64 and aarch64): download `PKGBUILD` from the release into an
empty folder and build it. It compiles the core from the tagged source.

```sh
makepkg -si
```

The tray needs a StatusNotifierItem host: Ubuntu's AppIndicator extension (on by default), KDE Plasma,
or `gnome-shell-extension-appindicator` on other GNOME desktops. Menu bar text shows where the host
supports labels.

**Windows 11** (x64 and ARM64): run `Burnrate-0.6.3-windows-<arch>-setup.exe`. It installs for the
current user only, so it needs no administrator rights; a portable `.zip` is there too. The files are
not code-signed yet, so SmartScreen asks once: **More info → Run anyway**. The panel uses WebView2,
which Windows 11 already has.

### Command line

The core works on its own too. In the app bundle it is `Contents/MacOS/burnrate-core`; the Linux
package installs it at `/usr/lib/burnrate/burnrate-core`, and on Windows it sits next to
`Burnrate.exe` as `burnrate-core.exe`.

| Command | Does |
|---|---|
| `burnrate-core summary` | Prints a table of today, week, month, year and all, then each tool's total. |
| `burnrate-core json` | Prints one snapshot as JSON. |
| `burnrate-core watch` | Streams snapshot, activity, done and error events as NDJSON. |
| `burnrate-core limits` | Prints the limits measured on this machine once (no network). |
| `burnrate-core quota` | Prints the live subscription limits once (network, read-only sign-in). |
| `burnrate-core docker` | Prints Docker's containers, Compose projects and disk use once (read-only). |
| `burnrate-core statusline` | The Claude Code status line hook; `install`, `uninstall` and `status` manage it. |
| `burnrate-core version` | Prints the version. |

| Flag | Effect |
|---|---|
| `--offline` | No network: the cached or built-in price list, no exchange rates. |
| `--no-fx` | Do not download exchange rates (cached rates are still used). |
| `--quotas` | `watch` only: also report subscription limits every 15 minutes. |
| `--rescan` | Forget the ledger and read every log again. |
| `--disable a,b` | Skip tools (`claude`, `codex`, `antigravity`, `gemini`). |
| `--days N` | `summary` only: add a row for the last N days. |
| `--exit-on-eof` | `watch` only: stop when standard input closes. |

<img src="docs/media/divider.svg" width="100%" alt="">

## Türkçe özet

Burnrate, Claude Code, Codex, Antigravity ve Gemini CLI'ın diskteki kayıtlarını okuyup bugün, bu hafta,
bu ay, bu yıl ve tüm geçmiş için kullanılan token'ı, bunun API liste fiyatıyla tutarını, aktif süreyi ve
abonelik limitlerinin ne kadarının kullanıldığını menü çubuğunda gösteren küçük bir uygulama. Limitler bu
Mac'te ölçülür (Claude Code'un kaydettiği limitler ve durum satırı, Codex ve Antigravity kayıtları); ağ üzerinden canlı kota isteğe
bağlıdır ve kapalı başlar. Panelde Genel sekmesi ve her araç için logolu bir sekme var; Genel'in kutuları
Ayarlar › Düzen'de telefon ana ekranı gibi dizilir. Pano penceresinde dönemler, Mac sensörleri ve geçmişi,
Docker ve dışa aktarma bulunur. macOS panelinin başlığındaki kahve fincanına tıklayınca Mac
boşta uyumaz (`caffeinate -i` gibi), bir daha tıklayınca uyuyabilir. Mac izleme salt okunurdur (root yok, fan kontrolü yok), Docker yalnız okuma
komutlarıyla okunur. Kayıtlar salt okunur açılır, istem ve yanıt metinleri okunmaz; fiyatı bilinmeyen model
sıfır sayılmaz. DotTiles tasarımı üç platformda da aynı: macOS menü çubuğu, Linux GTK 4 penceresi ve tepsisi,
Windows tepsi paneli (Pano penceresi ve Mac izleme yalnız macOS'ta). Canlı tur ve indirmeler:
[burnrate.kutluhangil.dev](https://burnrate.kutluhangil.dev).

<img src="docs/media/divider.svg" width="100%" alt="">

## Development

```sh
# Core: format, vet, race tests, then a summary of your own logs
cd core && gofmt -l . && go vet ./... && go test -race ./...
go run ./cmd/burnrate-core summary --days 7

# macOS app: UsageKit and MacMonitor tests, lint, Xcode project, build
cd app/Packages/UsageKit && swift test
cd app/Packages/MacMonitor && swift test
cd app && swiftlint lint --strict && xcodegen generate
xcodebuild -project Burnrate.xcodeproj -scheme Burnrate -configuration Debug build

# Release: string check, tests, universal Release build, DMG (add --install to replace the app)
./scripts/release-macos.sh

# Linux: logic tests without GTK on any machine; GTK tests and .deb in Docker (Ubuntu 24.04)
cd linux && python3 -m unittest discover -s tests
docker buildx build -f linux/packaging/Dockerfile --target deb --output dist/linux .

# Windows: tests on any machine, then cross-build zip + installer for x64 and ARM64 from the Mac
cd windows && go vet ./... && go test ./... && GOOS=windows go vet ./...
scripts/build-windows.sh 0.6.3   # needs wails3 (go install …/wails/v3/cmd/wails3@v3.1.0) and makensis

# Strings: regenerate the macOS catalogs from app/l10n/tr.json
python3 scripts/l10n.py

# README and website screenshots from the real views with example data (BURNRATE_MEDIA_LANG=tr for Turkish)
cd app/Packages/UsageKit && BURNRATE_MEDIA_DIR=/tmp/media swift test --filter MediaRenders
```

| Variable | Use |
|---|---|
| `CLAUDE_CONFIG_DIR` | Claude Code folders to read (comma-separated). |
| `CODEX_HOME` | Codex folder (default `~/.codex`). |
| `BURNRATE_DATA_DIR` | Ledger folder (default `~/Library/Application Support/Burnrate`, `$XDG_DATA_HOME/burnrate`, or `%LOCALAPPDATA%\Burnrate`). |
| `BURNRATE_CACHE_DIR` | Price and rate cache folder. |
| `BURNRATE_CONFIG_DIR` | Windows app: settings folder (default `%APPDATA%\Burnrate`). |
| `BURNRATE_CORE` | Linux and Windows apps: a core binary to run instead of the packaged one. |

`scripts/demo-logs.py` writes invented logs for screenshots; point the variables above at its folder.

```
core/      Go: cmd/burnrate-core, internal/{sources,pricing,ledger,live,engine,report,model}
app/       macOS: XcodeGen project, App/ (status item, panel window), Packages/UsageKit (UsageCore, UsageUI), Packages/MacMonitor
linux/     Python + GTK 4 / libadwaita: burnrate/{ui,tray}, packaging/ (Dockerfile, .deb, arch/PKGBUILD)
windows/   Go + Wails v3: tray, core process, settings; frontend/ (HTML, CSS, JS), build/ (manifest, NSIS)
site/      React 19 + TypeScript + Tailwind v4 landing page (TR/EN, SplitGapHero, live tour) + deploy/
scripts/   release, core build, Windows build, site deploy, icon, string catalogs, price catalog, demo logs
docs/      API.md (NDJSON contract), PLAN-v0.6.0-quotadeck-dottiles.md (current plan), linux/, windows/, arch/, media/
```

<div align="center">

<a href="https://github.com/kutluhangil"><img src="docs/media/signature.svg" width="100%" alt="Built by kutluhangil"></a>

<sub>MIT licensed · prices from <a href="https://models.dev">models.dev</a> · the banner's numbers and the screenshots' data are invented · tool logos from LobeHub Icons (MIT) and the Codex app, see <a href="licenses/README.md">licenses</a> · not affiliated with Anthropic, OpenAI or Google</sub>

</div>
