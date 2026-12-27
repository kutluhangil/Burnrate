# Burnrate Lite: App Store Connect texts

Screenshots: `screenshots/` (2880 × 1800, drawn from the real panel by `LiteRenders`). The names of
the tools appear only where they say which logs the app reads; never in the name, subtitle or keywords.

| Field | Value |
|---|---|
| Bundle ID | `io.github.kutluhangil.BurnrateLite` |
| SKU | `burnrate-lite` |
| Category | Developer Tools (secondary: Utilities) |
| Price | Free |
| Age rating | 4+ (every answer "None") |
| App Privacy | Data Not Collected |
| Encryption | Exempt (`ITSAppUsesNonExemptEncryption` = false) |
| Privacy policy | https://burnrate.kutluhangil.dev/lite/privacy.html |
| Support | https://burnrate.kutluhangil.dev/lite/support.html |
| Copyright | 2026 Kutluhan Gül |

## English (primary)

**Name:** Burnrate Lite

**Subtitle:** AI coding usage as weather

**Promotional text:** See how many tokens your AI coding tools use and what that would cost, as a small dot-matrix sky in your menu bar.

**Keywords:** tokens,cost,ai,coding,agent,usage,menu bar,developer,llm,tracker,monitor,spend,awake,terminal,cli

**Description:**

Burnrate Lite turns the usage of your AI coding tools into weather. A quiet hour is a clear sky. A busy one brings rain. The hills on the horizon are your last 24 hours.

It reads the logs that Claude Code, Codex, Antigravity, Gemini CLI and Copilot CLI already keep on your Mac, and shows:

• Tokens, estimated cost and active time for today, this week, this month, this year or all logs
• The last six hours, each compared with your own usual hour
• Seven days on one scale, split by tool
• Subscription limits, for tools that write them into their logs
• CPU and memory at a glance
• A coffee cup that keeps your Mac awake while a long task runs

Private by design. You choose which folders the app may read, and it only reads them. No account, no analytics, no tracking. Your prompts and the replies are never kept, and nothing about your usage leaves your Mac.

Costs are estimates at public API list prices, in US dollars, euros or Turkish lira. They are not a bill.

No tool installed yet? Turn on the sample data and look around.

Claude Code, Codex, Antigravity, Gemini and Copilot are trademarks of their owners. Burnrate Lite is independent and is not affiliated with or endorsed by them.

## Türkçe

**Ad:** Burnrate Lite

**Alt başlık:** AI kullanımı hava durumu gibi

**Tanıtım metni:** Yapay zekâ kodlama araçların kaç token kullanıyor, bu ne tutardı? Menü çubuğunda noktalardan küçük bir gökyüzü olarak gör.

**Anahtar kelimeler:** token,maliyet,yapay zeka,kodlama,ajan,kullanım,menü,geliştirici,takip,harcama,terminal

**Açıklama:**

Burnrate Lite, yapay zekâ kodlama araçlarının kullanımını hava durumuna çevirir. Sakin saatte gökyüzü açık. Yoğun saatte yağmur yağar. Ufuktaki tepeler son 24 saatin.

Claude Code, Codex, Antigravity, Gemini CLI ve Copilot CLI'ın Mac'inde zaten tuttuğu logları okur ve şunları gösterir:

• Bugün, bu hafta, bu ay, bu yıl ya da tüm loglar için token, tahmini maliyet ve etkin süre
• Son altı saat, her biri senin olağan saatinle karşılaştırılmış
• Tek ölçekte yedi gün, araçlara ayrılmış
• Loglarına yazan araçlar için abonelik limitleri
• Bir bakışta CPU ve bellek
• Uzun iş sürerken Mac'i uyanık tutan kahve fincanı

Gizlilik baştan düşünüldü. Uygulamanın hangi klasörleri okuyacağını sen seçersin, onları yalnızca okur. Hesap, analiz, izleme yok. Yazdıkların ve yanıtlar asla saklanmaz, kullanımınla ilgili hiçbir şey Mac'inden çıkmaz.

Maliyetler herkese açık API fiyatlarıyla tahmindir; dolar, euro ya da lira olarak gösterilir. Fatura değildir.

Henüz bir araç kurulu değil mi? Örnek veriyi aç ve gez.

Claude Code, Codex, Antigravity, Gemini ve Copilot sahiplerinin markalarıdır. Burnrate Lite bağımsızdır; bu şirketlerle bağlantılı ya da onlar tarafından onaylı değildir.

## Notes for App Review

Burnrate Lite is a menu bar app. No account or sign-in is needed.

To try it without any of the tools installed: launch the app, turn on "Sample data" in the window that opens, click Start. The panel opens under the weather glyph in the menu bar. Everything shown is then made-up data, marked "Sample".

To try it with a real log: create the folder ~/.claude/projects/demo, put the line below (with a current UTC time) into ~/.claude/projects/demo/demo.jsonl, then click "Allow…" beside Claude Code and "Allow" in the open panel.

{"type":"assistant","timestamp":"2026-12-27T09:00:00.000Z","sessionId":"demo","cwd":"/tmp/demo","requestId":"r1","message":{"id":"m1","model":"claude-opus-5-5","stop_reason":"end_turn","usage":{"input_tokens":1000,"output_tokens":2000}}}

Folder access: the tools keep their logs in hidden folders in the home folder. The app asks for each with the standard open panel, keeps a read-only security-scoped bookmark, and never writes there. A folder is closed again with one click in Settings.

burnrate-lite-core is a helper inside the bundle that parses the logs. It runs only while the app runs and inherits its sandbox.

Network: one daily download of a public price list (models.dev) and, if euro or lira is chosen, exchange rates (frankfurter.dev). Nothing is sent about the user. It can be turned off in Settings.

"Open at login" is off until the user turns it on (SMAppService). Keep Awake uses a public power assertion that is off at launch and released on quit.

Tool names are used only to say whose log format is read. The app contains none of their logos.
