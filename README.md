<div align="center">

<img src="docs/media/hero.svg" width="100%" alt="Burnrate: tokens, API-equivalent cost and active time for Claude Code, Codex, Antigravity and Gemini CLI in the menu bar">

[![Website](https://img.shields.io/badge/site-burnrate.kutluhangil.dev-d97757?style=for-the-badge&labelColor=0e0b09)](https://burnrate.kutluhangil.dev)
[![macOS 26](https://img.shields.io/badge/macOS-26-d97757?style=for-the-badge&labelColor=0e0b09&logo=apple&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Linux](https://img.shields.io/badge/Linux-GTK%204%20tray-7a8cff?style=for-the-badge&labelColor=0e0b09&logo=linux&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Windows 11](https://img.shields.io/badge/Windows%2011-tray-7a8cff?style=for-the-badge&labelColor=0e0b09&logo=windows11&logoColor=white)](https://github.com/kutluhangil/Burnrate/releases)
[![Go core](https://img.shields.io/badge/core-Go-5fbf7a?style=for-the-badge&labelColor=0e0b09&logo=go&logoColor=white)](core)
[![License](https://img.shields.io/badge/license-MIT-d97757?style=for-the-badge&labelColor=0e0b09)](LICENSE)

*A small menu bar meter for AI coding tools: tokens, what they would cost at API list prices, and the time spent.*<br>
*It reads the logs already on your disk, so it needs no account and no key, and everything that goes online can be turned off.*<br>
**[Interactive live tour & downloads → burnrate.kutluhangil.dev](https://burnrate.kutluhangil.dev/en/)**

<table>
<tr>
<td><img src="docs/media/panel.png" width="250" alt="The default panel: the Week tab with ~$25.12, a stacked bar chart, rows for Claude, Antigravity, Codex and Gemini CLI, and a Now row"></td>
<td><img src="docs/media/settings.png" width="250" alt="Settings, General tab: language, character, price refresh and click-only Check for updates"></td>
<td><img src="docs/media/panel-extras.png" width="250" alt="The panel with every extra on: tool details, subscription limits, projects and log files"></td>
</tr>
<tr>
<td align="center"><sub>The default panel</sub></td>
<td align="center"><sub>Settings &amp; manual update check</sub></td>
<td align="center"><sub>Every extra on</sub></td>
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
count), the number of sessions, and a stacked chart of the last two weeks or months. If you enter what
you pay per month, it shows how many times your plan paid for itself.

While any of the tools is working, Bit, a 12×12 pixel robot, walks in the menu bar (or the tray on
Linux and Windows). When a turn ends it hops, and it can play a sound.

The panel is kept simple on purpose. Tool details, projects, a 30-day period, log file counts and
subscription limits are extras: each is one switch in Settings, and all are off until you turn them on.

> Unknown prices stay unknown. A model that is not in the price list is counted in tokens and marked
> with a `+`; it is never priced as zero.

<img src="docs/media/divider.svg" width="100%" alt="">

## Features

| | |
|---|---|
| **Three platforms** | A SwiftUI menu bar app on macOS 26, a GTK 4 tray app on Linux, a Wails tray app on Windows 11. The same Go core runs under all three. |
| **Four tools** | Claude Code, Codex, Google Antigravity and Gemini CLI, each found automatically and switchable off. |
| **Five periods** | Today, Week (from Monday), Month, Year and All. The panel opens on the one you choose. |
| **API-equivalent cost** | Input, output, cache reads, 5-minute and 1-hour cache writes, and long-context tiers, per model. |
| **Fresh prices** | A built-in catalog of 92 models, refreshed once a day from [models.dev](https://models.dev). The refresh can be turned off. |
| **Active time** | Minutes with log activity; a pause of up to five minutes inside a session still counts. |
| **History that survives** | A ledger keeps daily totals, so the numbers stay when old logs are pruned. |
| **Live sessions** | A "Now" row lists what is working, with the tool, project folder and elapsed time. |
| **Bit** | Walks while an AI works, blinks its antenna, hops when a turn ends. Orbit and Bars are the alternatives. |
| **Menu bar text** | Nothing, today's cost, this week's cost or today's tokens beside the character. |
| **Turn sound** | Off, every turn, or only turns longer than two minutes. |
| **Plans** | Enter monthly fees for Claude, ChatGPT and Google AI; the panel shows the API value as a multiple. |
| **USD, EUR or TRY** | Daily rates from [frankfurter.dev](https://frankfurter.dev) (European Central Bank), or a rate you type in. |
| **Budget alerts** | A daily and a monthly limit; the panel shows a chip at 80 % and 100 %, and a notification comes once per period. |
| **Export** | The daily totals as CSV (`date,tool,cost_usd,tokens,active_minutes`) or the whole snapshot as JSON. |
| **Extras, off by default** | Per-tool details (token kinds, sessions, top model, 30 days), the period's top projects, a 30-day period, log file counts. |
| **Subscription limits** | Optional: the 5-hour and weekly use of Claude, Codex and Antigravity plans, with reset times. Off until you turn it on. |
| **Motion** | The panel grows out of the menu bar, bars rise from the baseline one after another, numbers count to their value. Reduce Motion turns it off. |
| **English and Turkish** | Follows the system language, or pick one in Settings. |
| **Check for updates** | Manual click-only check against GitHub Releases in Settings on macOS, Linux and Windows. Never checks in the background. |
| **Launch at login** | `SMAppService` on macOS, an XDG autostart entry on Linux, a `Run` key on Windows. |
| **Idle means idle** | The animation timer exists only while a session works: 0 % CPU otherwise (all three platforms). |

<img src="docs/media/divider.svg" width="100%" alt="">

## Honest numbers, by rule

| Rule | Why |
|---|---|
| Logs are opened read-only (SQLite `mode=ro`). | A meter must never change what it measures. |
| Only token counts, model names, timestamps, folder names and session ids are read. | Prompts and replies are never parsed, stored or shown. |
| Credentials and `~/.claude/settings.json` are never opened, unless you turn on subscription limits. | Token counts are in the logs; only limits are not. |
| With limits on, the saved Claude Code and Codex sign-in is read, never refreshed or written, and sent only to `api.anthropic.com` and `chatgpt.com`. Antigravity is asked through its own CLI (`agy /usage`). | The one feature that has to go online stays opt-in and narrow. |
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
    C -- "NDJSON: snapshot · activity · done · error · quota" --> M["macOS app<br/>SwiftUI menu bar"]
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

## Bit

| State | What Bit does |
|---|---|
| Nothing running | Stands still. No timer runs. |
| An AI is working | Walks, faster with two or three sessions at once. The chest light and antenna take the tool's colour. |
| A turn ends | Hops once, and plays a sound if you asked for one. |
| Reduce Motion is on | Stays still and only changes colour (macOS; the Linux and Windows panels drop their animations). |

The character is drawn in code, so it stays sharp and follows the menu bar's light or dark look.
Measured on an Apple M6 Mac mini: about 4–5 % CPU for the app while Bit walks, 0 % while idle, and
about 25 MB of memory for the core while it watches.

<img src="docs/media/divider.svg" width="100%" alt="">

## Install

**macOS 26** (Apple silicon and Intel): download `Burnrate-0.5.0.dmg` from
[Releases](https://github.com/kutluhangil/Burnrate/releases) and drag the app to Applications.
The app is ad-hoc signed, so the first launch needs a right-click → **Open**, or:

```sh
xattr -dr com.apple.quarantine "/Applications/Burnrate.app"
```

**Linux** (Ubuntu 24.04 or newer, amd64 and arm64): download the `.deb` for your machine and install it.

```sh
sudo apt install ./burnrate_0.5.0_amd64.deb
```

**Arch Linux and Arch Linux ARM** (x86_64 and aarch64): download `PKGBUILD` from the release into an
empty folder and build it. It compiles the core from the tagged source.

```sh
makepkg -si
```

The tray needs a StatusNotifierItem host: Ubuntu's AppIndicator extension (on by default), KDE Plasma,
or `gnome-shell-extension-appindicator` on other GNOME desktops. Menu bar text shows where the host
supports labels.

**Windows 11** (x64 and ARM64): run `Burnrate-0.5.0-windows-<arch>-setup.exe`. It installs for the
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
| `burnrate-core quota` | Prints the subscription limits once and exits. |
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

Burnrate, Claude Code, Codex, Antigravity ve Gemini CLI'ın diskteki kayıtlarını okuyup bugün, bu
hafta, bu ay, bu yıl ve tüm geçmiş için kullanılan token'ı, bunun API liste fiyatıyla tutarını ve
harcanan aktif süreyi menü çubuğunda gösteren küçük bir uygulama. macOS'ta SwiftUI, Linux'ta GTK 4,
Windows 11'de Wails ile sistem tepsisinde çalışır; üçü de aynı Go çekirdeğini (`burnrate-core`) kullanır.
Panel bilerek sade: araç ayrıntıları, projeler, 30 günlük dönem, kayıt dosyaları ve abonelik limitleri
Ayarlar'da tek tek açılan eklerdir, hepsi kapalı başlar. Tutarlar USD, EUR ya da TRY gösterilir (kurlar
günlük frankfurter.dev'den ya da elle); günlük/aylık bütçe uyarısı ve CSV/JSON dışa aktarma vardır.
Kayıtlar salt okunur açılır, istem ve yanıt metinleri okunmaz; fiyat ve kur indirmeleri kapatılabilir,
limitler yalnız açılınca giriş bilgisini salt okur, güncelleme denetimi yalnız Ayarlar'da tıklanınca çalışır.
Fiyatı bilinmeyen model sıfır sayılmaz, `+` ile işaretlenir. Bir yapay zekâ çalışırken Bit adlı piksel robot
yürür, tur bitince zıplar. Arayüz Türkçe ve İngilizcedir. Canlı önizleme ve indirmeler:
[burnrate.kutluhangil.dev](https://burnrate.kutluhangil.dev).

<img src="docs/media/divider.svg" width="100%" alt="">

## Development

```sh
# Core: format, vet, race tests (45), then a summary of your own logs
cd core && gofmt -l . && go vet ./... && go test -race ./...
go run ./cmd/burnrate-core summary --days 7

# macOS app: UsageKit and MacMonitor tests, lint, Xcode project, build
cd app/Packages/UsageKit && swift test
cd app/Packages/MacMonitor && swift test
cd app && swiftlint lint --strict && xcodegen generate
xcodebuild -project Burnrate.xcodeproj -scheme Burnrate -configuration Debug build

# Release: string check, tests, universal Release build, DMG (add --install to replace the app)
./scripts/release-macos.sh

# Linux: logic tests without GTK on any machine; GTK tests (19 in all) and .deb in Docker (Ubuntu 24.04)
cd linux && python3 -m unittest discover -s tests
docker buildx build -f linux/packaging/Dockerfile --target deb --output dist/linux .

# Windows: tests (9) on any machine, then cross-build zip + installer for x64 and ARM64 from the Mac
cd windows && go vet ./... && go test ./... && GOOS=windows go vet ./...
scripts/build-windows.sh 0.5.0   # needs wails3 (go install …/wails/v3/cmd/wails3@v3.1.0) and makensis

# Strings: regenerate the macOS catalogs from app/l10n/tr.json
python3 scripts/l10n.py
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
docs/      API.md (NDJSON contract), PLAN.md (Turkish plan), linux/, windows/ and arch/ (test guides), media/
```

<div align="center">

<a href="https://github.com/kutluhangil"><img src="docs/media/signature.svg" width="100%" alt="Built by kutluhangil"></a>

<sub>MIT licensed · prices from <a href="https://models.dev">models.dev</a> · the banner's numbers and the screenshots' demo logs are invented · not affiliated with Anthropic, OpenAI or Google</sub>

</div>
