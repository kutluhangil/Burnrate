# Burnrate Lite: App Store Connect texts

Screenshots: `screenshots/` (2880 × 1800, drawn from the real panel by `LiteRenders`). The names of
the tools appear only where they say which logs the app reads; never in the name, subtitle or keywords.
Every keyword has more than two characters, as App Store Connect asks; the list may take 100 bytes.

**The name is not settled.** "Burnrate: AI Usage & Limits" by another developer has been on the Mac App
Store since 2026-11-06 and does nearly the same job (guideline 4.1(c)); see
`docs/release-audit/RELEASE_READINESS_REPORT.md`, finding AR-01.

| Field | Value |
|---|---|
| Bundle ID | `io.github.kutluhangil.BurnrateLite` |
| SKU | `burnrate-lite` |
| Category | Developer Tools (secondary: Utilities) |
| Price | Free |
| Age rating | 13+: "Cartoon or Fantasy Violence" is **Frequent** (the pixel fighters), every other answer "None" (guideline 2.3.6) |
| Sign in with Apple | Not needed: the app has no account or login of any kind (guideline 4.8) |
| Export compliance | Uses only the system's HTTPS |
| Availability | Every country and region |
| App Privacy | Data Not Collected |
| Encryption | Exempt (`ITSAppUsesNonExemptEncryption` = false) |
| Privacy policy | https://burnrate.kutluhangil.dev/lite/privacy.html |
| Support | https://burnrate.kutluhangil.dev/lite/support.html |
| Copyright | 2026 Kutluhan Gül |

## English (primary)

**Name:** Burnrate Lite

**Subtitle:** Pixel meter for AI coding

**Promotional text:** See how many tokens your AI coding tools use and what that would cost, with a pixel character at work in your menu bar.

**Keywords:** tokens,cost,coding,agent,usage,menu bar,developer,llm,tracker,monitor,spend,limits,terminal,cli

**Description:**

Burnrate Lite puts a small pixel character in your menu bar for each AI coding tool. When the tool works, its character works: a fox at the pot, a robot at the terminal, a saucer in flight. When nothing runs, it sleeps.

It reads the logs that Claude Code, Codex, Antigravity, Gemini CLI and Copilot CLI already keep on your Mac, and shows:

• Tokens, estimated cost and active time for today, this week, this month, this year or all logs
• Subscription limits of the last 5 hours and 7 days with their reset time, as your tools last recorded it, or an estimate from your plan for Claude
• Your tools fight for the day: every blow is tokens they really used, sub-agents join in, and at midnight there is a winner
• Six ultras, beams that clash, a rage near the limit; click a fighter to hit it or throw it across the arena
• A weekly boss that all your tools fight together: it falls when you reach an average week's tokens
• Levels with belts and new colours, and twelve badges
• A card of the week to share, and a desktop widget with the score and the limits
• A notification when a limit is nearly used up, if you want one
• What each tool used and how long it was active
• Four screens: colour, amber, green and ice
• CPU and memory at a glance
• A coffee cup that keeps your Mac awake while a long task runs

Private by design. You choose which folders and files the app may read, and it only reads them. No account, no analytics, no tracking. Your prompts and the replies are never kept, and nothing about your usage leaves your Mac.

Costs are estimates at public API list prices, in US dollars, euros or Turkish lira. They are not a bill.

No tool installed yet? Turn on the sample data and look around.

Claude Code, Codex, Antigravity, Gemini and Copilot are trademarks of their owners. Burnrate Lite is independent and is not affiliated with or endorsed by them.

## Türkçe

**Ad:** Burnrate Lite

**Alt başlık:** Yapay zekâ kullanım ölçeri

**Tanıtım metni:** Yapay zekâ kodlama araçların kaç token kullanıyor, bu ne tutardı? Menü çubuğunda çalışan piksel bir karakterle gör.

**Anahtar kelimeler:** token,maliyet,yapay zeka,kodlama,ajan,kullanım,menü,geliştirici,takip,harcama,terminal

**Açıklama:**

Burnrate Lite, her yapay zekâ kodlama aracı için menü çubuğuna küçük bir piksel karakter koyar. Araç çalışınca karakteri de çalışır: tencere başında bir tilki, terminal başında bir robot, havada bir uçan daire. Çalışan yoksa uyur.

Claude Code, Codex, Antigravity, Gemini CLI ve Copilot CLI'ın Mac'inde zaten tuttuğu logları okur ve şunları gösterir:

• Bugün, bu hafta, bu ay, bu yıl ya da tüm loglar için token, tahmini maliyet ve etkin süre
• Araçlarının son kaydettiği hâliyle 5 saatlik ve 7 günlük abonelik limitleri ve sıfırlanma saatleri; istersen Claude için planından tahmin
• Araçların gün için dövüşür: her vuruş gerçekten kullandıkları token, alt ajanlar da katılır, gece yarısı kazanan belli olur
• Altı ultra, çarpışan ışınlar, limite yaklaşınca öfke; dövüşçüye tıklayıp vur ya da tutup fırlat
• Bütün araçlarının birlikte dövüştüğü haftalık patron: ortalama bir haftanın token'ına ulaşınca devrilir
• Kuşak ve yeni renk getiren seviyeler, on iki rozet
• Paylaşılacak haftalık kart, puanı ve limitleri gösteren masaüstü araç takımı
• İstersen bir limit dolmak üzereyken bildirim
• Her aracın ne kullandığı ve ne kadar çalıştığı
• Dört ekran: renkli, kehribar, yeşil ve buz
• Bir bakışta CPU ve bellek
• Uzun iş sürerken Mac'i uyanık tutan kahve fincanı

Gizlilik baştan düşünüldü. Uygulamanın hangi klasör ve dosyaları okuyacağını sen seçersin, onları yalnızca okur. Hesap, analiz, izleme yok. Yazdıkların ve yanıtlar asla saklanmaz, kullanımınla ilgili hiçbir şey Mac'inden çıkmaz.

Maliyetler herkese açık API fiyatlarıyla tahmindir; dolar, euro ya da lira olarak gösterilir. Fatura değildir.

Henüz bir araç kurulu değil mi? Örnek veriyi aç ve gez.

Claude Code, Codex, Antigravity, Gemini ve Copilot sahiplerinin markalarıdır. Burnrate Lite bağımsızdır; bu şirketlerle bağlantılı ya da onlar tarafından onaylı değildir.

## Notes for App Review

Burnrate Lite is a menu bar app. No account or sign-in is needed.

To try it without any of the tools installed: launch the app, click Continue in the window that opens, turn on "Sample data" on its second page, then click Continue to the last page and Start. The panel opens under the pixel character in the menu bar. Everything shown is then made-up data, marked "Sample".

To try it with a real log: create the folder ~/.claude/projects/demo, put the line below (with a current UTC time) into ~/.claude/projects/demo/demo.jsonl, then click "Allow…" beside Claude Code and "Allow" in the open panel.

{"type":"assistant","timestamp":"2026-12-27T09:00:00.000Z","sessionId":"demo","cwd":"/tmp/demo","requestId":"r1","message":{"id":"m1","model":"claude-opus-5-5","stop_reason":"end_turn","usage":{"input_tokens":1000,"output_tokens":2000}}}

Folder access: the tools keep their logs in hidden folders in the home folder. The app asks for each with the standard open panel, keeps a read-only security-scoped bookmark, and never writes there. The only file the app writes for the user is the picture of a day's or a week's winner, where they choose to save it in the standard save panel (hence the read-write entitlement for files the user selects). A folder is closed again with one click in Settings.

~/.claude.json is optional and asked for on its own, the same way. Claude Code saves the user's subscription limits there. The app decodes only the limit percentages, their reset times and the time of the reading; nothing else in the file is kept, shown or sent.

burnrate-lite-core is a helper inside the bundle that parses the logs. It runs only while the app runs and inherits its sandbox.

Network: one daily download of a public price list (models.dev) and, if euro or lira is chosen, exchange rates (frankfurter.dev). Nothing is sent about the user. It can be turned off in Settings.

The desktop widget shows the score and the limits. The app writes them to a small file in the app group it shares with the widget; the widget reads nothing else and makes no network request. Notifications are local, off until the user turns them on in Settings, and sent only when a limit is 90 % used.

"Open at login" is off until the user turns it on (SMAppService). Keep Awake uses a public power assertion that is off at launch and released on quit.

The fight, its levels, badges and weekly boss are a view of the usage numbers. There is nothing to buy or win, and nothing depends on chance. Clicking or dragging a fighter only animates it and changes no number.

Tool names are used only to say whose log format is read. The app contains none of their logos or mascots; the pixel characters are original.
