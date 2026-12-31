# Notes for App Review

Paste the text below into App Store Connect (limit: 4000 bytes). Source: `docs/lite/store.md`.

Tokenjutsu is a menu bar app. No account or sign-in is needed.

To try it without any of the tools installed: launch the app, click Continue in the window that opens, turn on "Sample data" on its second page, then click Continue to the last page and Start. The panel opens under the pixel character in the menu bar. Everything shown is then made-up data, marked "Sample".

To try it with a real log: create the folder ~/.claude/projects/demo, put the line below (with a current UTC time) into ~/.claude/projects/demo/demo.jsonl, then click "Allow…" beside Claude Code and "Allow" in the open panel.

{"type":"assistant","timestamp":"2026-12-27T09:00:00.000Z","sessionId":"demo","cwd":"/tmp/demo","requestId":"r1","message":{"id":"m1","model":"claude-opus-5-5","stop_reason":"end_turn","usage":{"input_tokens":1000,"output_tokens":2000}}}

Folder access: the tools keep their logs in hidden folders in the home folder. The app asks for each with the standard open panel, keeps a read-only security-scoped bookmark, and never writes there. The only file the app writes for the user is the picture of a day's or a week's winner, where they choose to save it in the standard save panel (hence the read-write entitlement for files the user selects). A folder is closed again with one click in Settings.

~/.claude.json is optional and asked for on its own, the same way. Claude Code saves the user's subscription limits there. The app decodes only the limit percentages, their reset times and the time of the reading; nothing else in the file is kept, shown or sent.

tokenjutsu-core is a helper inside the bundle that parses the logs. It runs only while the app runs and inherits its sandbox.

Network: one daily download of a public price list (models.dev) and, while costs are shown in euros or lira, exchange rates (frankfurter.dev). The currency starts as the one of the Mac's region and can be changed in the panel's menu. Nothing is sent about the user. It can be turned off in Settings.

The desktop widget shows the score and the limits. The app writes them to a small file in the app group it shares with the widget; the widget reads nothing else and makes no network request. Notifications are local, off until the user turns them on in Settings, and sent only when a limit is 90 % used.

"Open at login" is off until the user turns it on (SMAppService). Keep Awake uses a public power assertion that is off at launch and released on quit.

The fight, its levels, badges and weekly boss are a view of the usage numbers. There is nothing to buy or win, and nothing depends on chance. Clicking or dragging a fighter only animates it and changes no number.

Tool names are used only to say whose log format is read. The app contains none of their logos or mascots; the pixel characters are original.
