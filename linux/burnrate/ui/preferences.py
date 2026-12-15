"""Settings: General, Panel, Layout, Limits, Money, Tools and Tray, the pages of the macOS and
Windows apps, as libadwaita rows of glass on the DotTiles sand."""

from __future__ import annotations

import threading
from collections.abc import Callable

from gi.repository import Adw, Gio, GLib, Gtk

from .. import __version__, autostart, board, fmt, update_check
from ..board import PERIOD_NAMES, TILE_NAMES
from ..config import CURRENCIES, HIDDEN_TILES, MENU_TEXTS, PLAN_CHOICES, SOUNDS, TILES
from ..i18n import _
from ..model import _parse_ts as parse_time
from .widgets import icon_name, mark

PLAN_NAMES = {"pro": "Pro", "max-5x": "Max 5x", "max-20x": "Max 20x", "pro-plus": "Pro+", "max": "Max",
              "business": "Business", "enterprise": "Enterprise"}
TILE_ICONS = {  # each tile's icons, most specific first; the theme decides which exists
    "cost": ("emblem-money-symbolic", "accessories-calculator-symbolic"),
    "limits": ("speedometer-symbolic", "power-profile-performance-symbolic", "battery-level-50-symbolic"),
    "tokens": ("format-text-symbolic", "insert-text-symbolic"),
    "active": ("alarm-symbolic", "preferences-system-time-symbolic"),
    "spend": ("view-continuous-symbolic", "x-office-spreadsheet-symbolic"),
    "tools": ("view-list-symbolic",),
    "projects": ("folder-symbolic",),
    "sessions": ("utilities-terminal-symbolic",),
    "docker": ("package-x-generic-symbolic", "folder-symbolic"),
    "coverage": ("text-x-generic-symbolic",),
}


def combo(title: str, options: list[tuple[str, str]], current: str, on_change: Callable[[str], None],
          subtitle: str = "") -> Adw.ComboRow:
    row = Adw.ComboRow(title=title, subtitle=subtitle, model=Gtk.StringList.new([text for _key, text in options]))
    keys = [key for key, _text in options]
    row.set_selected(keys.index(current) if current in keys else 0)
    row.connect("notify::selected", lambda r, _p: on_change(keys[r.get_selected()]))
    return row


def switch(title: str, active: bool, on_change: Callable[[bool], None], subtitle: str = "") -> Adw.SwitchRow:
    row = Adw.SwitchRow(title=title, subtitle=subtitle, active=active)
    row.connect("notify::active", lambda r, _p: on_change(r.get_active()))
    return row


def group(title: str = "", description: str = "", rows: tuple = ()) -> Adw.PreferencesGroup:
    g = Adw.PreferencesGroup(title=title, description=description)
    for row in rows:
        g.add(row)
    return g


def button_row(title: str, subtitle: str, text: str, on_click: Callable[[], None], accent: bool = False) -> Adw.ActionRow:
    row = Adw.ActionRow(title=title, subtitle=subtitle)
    button = Gtk.Button(label=text, valign=Gtk.Align.CENTER)
    if accent:
        button.add_css_class("suggested-action")
    button.connect("clicked", lambda *_a: on_click())
    row.add_suffix(button)
    return row


class PreferencesDialog(Adw.PreferencesDialog):
    """`state` is the app's State; `on_statusline("install" | "uninstall")` asks the core and calls
    `rebuild("limits")` when it answers."""

    def __init__(self, state, on_change: Callable[[], None], on_rescan: Callable[[], None],
                 on_statusline: Callable[[str], None] | None = None):
        super().__init__(title=_("Settings"), css_classes=["dottiles-prefs"])
        self.state = state
        self.prefs = state.prefs
        self.on_change = on_change
        self.on_rescan = on_rescan
        self.on_statusline = on_statusline or (lambda _arg: None)
        self.pages: dict[str, Adw.PreferencesPage] = {}
        self.rebuild()

    @property
    def snapshot(self):
        return self.state.snapshot

    def rebuild(self, show: str | None = None) -> None:
        shown = show or self.get_visible_page_name()
        for page in self.pages.values():
            self.remove(page)
        builders = (("general", _("General"), "preferences-system-symbolic", self._general),
                    ("panel", _("Panel"), "view-grid-symbolic", self._panel),
                    ("layout", _("Layout"), "view-app-grid-symbolic", self._layout),
                    ("limits", _("Limits"), icon_name(*TILE_ICONS["limits"]), self._limits),
                    ("money", _("Money"), icon_name(*TILE_ICONS["cost"]), self._money),
                    ("tools", _("Tools"), "view-list-symbolic", self._tools),
                    ("tray", _("Tray"), "face-smile-symbolic", self._tray))
        self.pages = {}
        for name, title, icon, build in builders:
            page = Adw.PreferencesPage(title=title, icon_name=icon, name=name)
            for g in build():
                page.add(g)
            self.pages[name] = page
            self.add(page)
        if shown in self.pages:
            self.set_visible_page_name(shown)

    def _set(self, name: str, value, rebuild: str | None = None) -> None:
        setattr(self.prefs, name, value)
        self.prefs.save()
        self.on_change()
        if rebuild:
            GLib.idle_add(lambda: self.rebuild(rebuild) and False)

    # Pages ------------------------------------------------------------------------------------

    def _general(self):
        p = self.prefs
        sounds = {"off": _("Off"), "every_turn": _("Every finished turn"), "long_turns": _("Turns over 2 minutes")}
        yield group(rows=(
            combo(_("Language"), [("system", _("System")), ("en", "English"), ("tr", "Türkçe")], p.language,
                  lambda v: self._set("language", v, "general")),
            switch(_("Launch at login"), autostart.enabled(), autostart.set_enabled),
            switch(_("Keep running in the tray"), p.run_in_background, lambda v: self._set("run_in_background", v),
                   _("Closing the window leaves the tray icon.")),
            combo(_("Sound"), [(k, sounds[k]) for k in SOUNDS], p.sound, lambda v: self._set("sound", v),
                  _("When a tool finishes its turn")),
        ))
        yield group(_("Prices"), _("Costs are worked out from list prices for API use. With this off, the copy "
                                   "shipped with the app is used."), (
            switch(_("Refresh prices online"), p.refresh_prices, lambda v: self._set("refresh_prices", v),
                   _("models.dev, once a day")),
            button_row(_("Usage ledger"), _("Logs are only read, never changed."), _("Rescan all logs…"),
                       self._confirm_rescan),
        ))
        yield self._updates_group()

    def _panel(self):
        p = self.prefs
        texts = {"none": _("Nothing"), "today_cost": _("Today's cost"), "week_cost": _("This week's cost"),
                 "today_tokens": _("Today's tokens")}
        yield group(rows=(
            combo(_("Opens on"), [(k, _(PERIOD_NAMES[k])) for k in p.periods], p.default_period,
                  lambda v: self._set("default_period", v), _("The period Overview shows first")),
            switch(_("Open with the working tool"), p.open_on_tool, lambda v: self._set("open_on_tool", v),
                   _("The window opens on the tab of the tool that is working")),
            switch(_("30-day period"), p.show_last30, lambda v: self._set("show_last30", v, "panel"),
                   _("Adds 30d to the period picker")),
        ))
        yield group(_("Tray"), rows=(
            combo(_("Top bar text"), [(k, texts[k]) for k in MENU_TEXTS], p.menu_text,
                  lambda v: self._set("menu_text", v)),
        ))

    def _layout(self):
        """Overview's boxes in order: arrows move one, − hides it, + brings it back."""
        p = self.prefs
        order, hidden = list(p.panel_order), set(p.hidden_tiles)
        shown = [t for t in order if t not in hidden]

        def store(new_order: list[str], new_hidden: set[str]) -> None:
            self.prefs.panel_order = new_order
            self.prefs.hidden_tiles = [t for t in TILES if t in new_hidden]
            self._set("panel_order", new_order, "layout")

        def move(tid: str, step: int) -> None:
            i = shown.index(tid)
            j = i + step
            if 0 <= j < len(shown):
                rest = [t for t in order if t != tid]
                at = rest.index(shown[j]) + (1 if step > 0 else 0)
                rest.insert(at, tid)
                store(rest, hidden)

        on = Adw.PreferencesGroup(title=_("Shown on Overview"),
                                  description=_("The arrows move a box; two half boxes share a row."))
        for i, tid in enumerate(shown):
            row = Adw.ActionRow(title=_(TILE_NAMES[tid]),
                                subtitle=_("Half width: two share a row") if tid in ("tokens", "active") else "")
            row.add_prefix(Gtk.Image(icon_name=icon_name(*TILE_ICONS[tid])))
            for icon, step, ok in (("go-up-symbolic", -1, i > 0), ("go-down-symbolic", 1, i < len(shown) - 1)):
                b = Gtk.Button(icon_name=icon, valign=Gtk.Align.CENTER, sensitive=ok, css_classes=["flat"],
                               tooltip_text=_("Move up") if step < 0 else _("Move down"))
                b.connect("clicked", lambda *_a, t=tid, s=step: move(t, s))
                row.add_suffix(b)
            rm = Gtk.Button(label="−", valign=Gtk.Align.CENTER, css_classes=["round", "rm"],
                            tooltip_text=_("Hide {name}").format(name=_(TILE_NAMES[tid])))
            rm.connect("clicked", lambda *_a, t=tid: store(order, hidden | {t}))
            row.add_suffix(rm)
            on.add(row)
        yield on
        off = [t for t in order if t in hidden]
        if off:
            g = Adw.PreferencesGroup(title=_("Hidden"))
            for tid in off:
                row = Adw.ActionRow(title=_(TILE_NAMES[tid]), css_classes=["off"])
                row.add_prefix(Gtk.Image(icon_name=icon_name(*TILE_ICONS[tid])))
                add = Gtk.Button(label="+", valign=Gtk.Align.CENTER, css_classes=["round", "add"],
                                 tooltip_text=_("Show {name}").format(name=_(TILE_NAMES[tid])))
                add.connect("clicked", lambda *_a, t=tid: store(order, hidden - {t}))
                row.add_suffix(add)
                g.add(row)
            yield g
        yield group(rows=(button_row(_("Default layout"), "", _("Reset"),
                                     lambda: store(list(TILES), set(HIDDEN_TILES))),))

    def _statusline_row(self) -> Adw.ActionRow:
        st = self.state.statusline or {}
        detail = _("Claude Code passes its limits to its status line. Burnrate keeps only those numbers and runs "
                   "your own status line behind it.")
        if st.get("installed"):
            reading = st.get("reading_at")
            detail = (_("Allowed · last reading {t}").format(t=board.ago(parse_time(reading))) if reading
                      else _("Allowed · the first reading comes with Claude Code's next reply"))
            row = button_row(_("Claude: status line"), detail, _("Undo"), lambda: self.on_statusline("uninstall"))
        else:
            if st.get("other_command"):
                detail = _("Your status line keeps working: Burnrate runs it behind its own and passes its output through.")
            row = button_row(_("Claude: status line"), detail, _("Allow"), lambda: self.on_statusline("install"), True)
        problem = self.state.problems.get("statusline")
        if problem:
            row.set_subtitle(problem)
            row.add_css_class("bad")
        return row

    def _reading(self, pid: str) -> str:
        b = next((x for x in board.limit_board(self.snapshot, None, self.prefs) if x.id == pid), None)
        c = next((w for w in b.windows if w.kind == "measured"), None) if b else None
        if c:
            used = min(100.0, c.used)
            return f"{board.window_title(c)} · " + _("{u} used, {l} left").format(
                u=board.percent(used), l=board.percent(max(0.0, 100 - c.used)))
        return {"codex": _("Read from its logs once Codex reports a limit"),
                "antigravity": _("Read from its logs when a model runs out"),
                "copilot": _("Read from its logs when the monthly allowance runs out")}[pid]

    def _limits(self):
        p = self.prefs

        def plan(pid: str):
            def pick(v: str) -> None:
                plans = dict(self.prefs.plans)
                plans.pop(pid, None) if not v else plans.__setitem__(pid, v)
                self._set("plans", plans)
            return pick

        measured = Adw.PreferencesGroup(title=_("Measured on this computer"), description=_(
            "Nothing goes over the network for these. ~/.claude/settings.json changes only after you click Allow, "
            "with a backup; Undo puts the file back byte for byte."))
        measured.add(self._statusline_row())
        for pid in ("codex", "antigravity", "copilot"):
            row = Adw.ActionRow(title=fmt.provider_name(pid), subtitle=self._reading(pid))
            row.add_suffix(Gtk.Label(label=_("automatic"), css_classes=["dim-label"]))
            measured.add(row)
        yield measured
        yield group(_("Plans"), _("Estimates are marked as such and never alert."), (
            combo(_("Claude plan"), [("", _("Not set"))] + [(k, PLAN_NAMES[k]) for k in PLAN_CHOICES["claude"]],
                  p.plans.get("claude", ""), plan("claude"), _("Estimates the windows Claude does not report")),
            combo(_("Copilot plan"), [("", _("Not set"))] + [(k, PLAN_NAMES[k]) for k in PLAN_CHOICES["copilot"]],
                  p.plans.get("copilot", ""), plan("copilot"), _("Estimates the monthly allowance")),
        ))
        yield group(_("Alerts"), rows=(
            switch(_("Limit alerts"), p.limit_alerts, lambda v: self._set("limit_alerts", v),
                   _("A notification at 80% and 100% of a measured window, once per window")),
        ))
        yield group(_("Live quota"), _(
            "The one part that goes online. It reads the sign-in Claude Code (.credentials.json) and Codex "
            "(auth.json) saved, without changing or keeping it, and sends it only to their own usage endpoints, "
            "api.anthropic.com and chatgpt.com. Antigravity is asked through its CLI (agy /usage), only when its "
            "Google sign-in is saved."), (
            switch(_("Live quota over the network"), p.show_quotas, lambda v: self._set("show_quotas", v),
                   _("Off by default")),
        ))

    def _money(self):
        p = self.prefs
        fx = self.snapshot.fx if self.snapshot else None
        currency = Adw.PreferencesGroup(title=_("Currency"), description=_(
            "Rates are the European Central Bank's, via frankfurter.dev, fetched once a day. "
            "Costs are still worked out in US dollars."))
        currency.add(combo(_("Show costs in"), [(c, c) for c in CURRENCIES], p.currency,
                           lambda v: self._set("currency", v, "money")))
        if p.currency != "USD":
            currency.add(switch(_("Download rates daily"), p.fetch_rates, lambda v: self._set("fetch_rates", v)))
            rate = Adw.SpinRow.new_with_range(0, 100000, 0.01)
            rate.set_digits(4)
            rate.set_title(_("Rate"))
            rate.set_subtitle(self._rate_status(fx))
            rate.set_value(p.manual_rates.get(p.currency, 0))

            def rate_changed(r, _p):
                rates = dict(self.prefs.manual_rates)
                if r.get_value() > 0:
                    rates[self.prefs.currency] = r.get_value()
                else:
                    rates.pop(self.prefs.currency, None)
                self._set("manual_rates", rates)
                r.set_subtitle(self._rate_status(fx))
            rate.connect("notify::value", rate_changed)
            currency.add(rate)
        yield currency
        yield group(_("Budget"), _("A notification when you get close to a limit and when you reach it, once a day "
                                   "or month. Leave empty for none."), (
            self._amount(_("Daily limit"), "daily_budget", fx), self._amount(_("Monthly limit"), "monthly_budget", fx)))
        yield group(_("Plan fees"), _("Monthly fees you pay. The cost box compares them with the API value of your usage."),
                    tuple(self._amount(name, "subscriptions", fx, pid)
                          for pid, name in (("claude", "Claude"), ("codex", "ChatGPT"), ("antigravity", "Google AI"))))

    def _tools(self):
        sources = self.snapshot.sources if self.snapshot else {}
        files = self.snapshot.files if self.snapshot else {}
        g = Adw.PreferencesGroup(description=_("Only the logs these tools write in your user folder are read. "
                                               "Turning one off skips its logs."))
        names = {"claude": "Claude Code", "codex": "Codex", "antigravity": "Antigravity", "gemini": "Gemini CLI",
                 "copilot": "Copilot CLI"}
        for pid in ("claude", "codex", "antigravity", "gemini", "copilot"):
            state = sources.get(pid)
            detail = self.state.problems.get(pid) or {
                "ok": _("Found · {n} log files").format(n=files.get(pid, 0)),
                "partial": _("Found, some records skipped"), "missing": _("Not found on this computer"),
                "disabled": _("Off")}.get(state, "")

            def toggle(on: bool, pid=pid):
                disabled = set(self.prefs.disabled)
                disabled.discard(pid) if on else disabled.add(pid)
                self._set("disabled", sorted(disabled))
            row = switch(names[pid], pid not in self.prefs.disabled, toggle, detail)
            row.add_prefix(mark(pid, 16))
            g.add(row)
        yield g

    def _tray(self):
        p = self.prefs
        yield group(description=_("Nothing runs while no tool works: the tray icon has no timer when idle."), rows=(
            switch(_("Show character"), p.character != "none", lambda v: self._set("character", "claude" if v else "none"),
                   _("The Claude character works in the tray while a tool works and sleeps when it stops")),
            switch(_("Smooth animation"), p.smooth_character, lambda v: self._set("smooth_character", v),
                   _("Every frame; uses more CPU")),
            switch(_("Sleep animation when idle"), p.idle_animation, lambda v: self._set("idle_animation", v),
                   _("Off: the character holds still until a tool works, and nothing runs while idle")),
            switch(_("Show status words"), p.show_working_text, lambda v: self._set("show_working_text", v),
                   _("Next to the character while a tool works")),
            switch(_("Show elapsed timer"), p.show_working_timer, lambda v: self._set("show_working_timer", v)),
        ))

    # Pieces -----------------------------------------------------------------------------------

    def _updates_group(self) -> Adw.PreferencesGroup:
        g = Adw.PreferencesGroup(title=_("Updates"), description=_("Checks GitHub Releases only when you click."))
        row = Adw.ActionRow(title=_("Version {v}").format(v=__version__))
        controls = Gtk.Box(spacing=6, valign=Gtk.Align.CENTER)
        spinner = Gtk.Spinner(visible=False)
        download = Gtk.Button(label=_("Download"), visible=False, css_classes=["suggested-action"])
        check = Gtk.Button(label=_("Check for updates"))
        for w in (spinner, download, check):
            controls.append(w)
        row.add_suffix(controls)
        target = [""]
        download.connect("clicked", lambda *_a: target[0] and Gio.AppInfo.launch_default_for_uri(target[0], None))

        def finish(state: str, rel):
            spinner.stop()
            spinner.set_visible(False)
            check.set_sensitive(True)
            if state == "available" and rel is not None:
                target[0] = update_check.download_url(rel)
                row.set_subtitle(_("Version {v} is available").format(v=rel.version))
                download.set_visible(True)
                check.set_label(_("Check again"))
            elif state == "up_to_date":
                row.set_subtitle(_("You have the latest version."))
                check.set_label(_("Check again"))
            else:
                row.set_subtitle(_("Could not check for updates."))
                check.set_label(_("Try again"))
            return False

        def start(*_a):
            check.set_sensitive(False)
            download.set_visible(False)
            spinner.set_visible(True)
            spinner.start()
            row.set_subtitle(_("Checking…"))
            threading.Thread(target=lambda: GLib.idle_add(finish, *update_check.check_latest(__version__)),
                             daemon=True).start()

        check.connect("clicked", start)
        g.add(row)
        return g

    def _confirm_rescan(self) -> None:
        dialog = Adw.AlertDialog(heading=_("Rescan all logs?"),
                                 body=_("The ledger is rebuilt from the logs on disk. Days whose logs were deleted are lost."))
        dialog.add_response("cancel", _("Cancel"))
        dialog.add_response("rescan", _("Rescan"))
        dialog.set_response_appearance("rescan", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.connect("response", lambda _d, r: self.on_rescan() if r == "rescan" else None)
        dialog.present(self)

    def _rate_status(self, fx) -> str:
        code = self.prefs.currency
        if self.prefs.manual_rates.get(code):
            return _("Typed in by hand")
        if fx and code in fx.rates:
            return _("1 USD = {rate} {code} · {date}").format(rate=f"{fx.rates[code]:.2f}", code=code, date=fx.date)
        return _("No rate yet: costs stay in USD")

    def _amount(self, title: str, name: str, fx, key: str | None = None) -> Adw.SpinRow:
        """A USD amount edited in the chosen currency."""
        cur = self.prefs.display(fx)
        row = Adw.SpinRow.new_with_range(0, 1_000_000, 1)
        row.set_digits(2)  # cents: without it the row keeps whole numbers only
        row.set_title(title)
        row.set_subtitle(_("{code} per month").format(code=cur.code) if key else cur.code)
        usd = getattr(self.prefs, name).get(key, 0) if key else getattr(self.prefs, name)
        row.set_value(round(usd * cur.rate, 2))

        def changed(r, _p):
            value = max(0.0, r.get_value() / cur.rate)
            if key is None:
                self._set(name, value)
                return
            subs = dict(self.prefs.subscriptions)
            subs.pop(key, None) if value <= 0 else subs.__setitem__(key, value)
            self._set(name, subs)
        row.connect("notify::value", changed)
        return row
