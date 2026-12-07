"""Preferences: General, Panel, Money, Providers and Character, the same as the macOS settings."""

from __future__ import annotations

from collections.abc import Callable
import threading

from gi.repository import Adw, Gio, GLib, Gtk

from .. import __version__, autostart, fmt, update_check
from ..config import CHARACTERS, CURRENCIES, MENU_TEXTS, SOUNDS, Preferences
from ..i18n import _
from ..model import PERIOD_IDS, Rates
from .window import PERIOD_NAMES


def combo(title: str, options: list[tuple[str, str]], current: str, on_change: Callable[[str], None]) -> Adw.ComboRow:
    row = Adw.ComboRow(title=title, model=Gtk.StringList.new([label for _key, label in options]))
    keys = [key for key, _label in options]
    row.set_selected(keys.index(current) if current in keys else 0)
    row.connect("notify::selected", lambda r, _p: on_change(keys[r.get_selected()]))
    return row


def switch(title: str, active: bool, on_change: Callable[[bool], None], subtitle: str = "") -> Adw.SwitchRow:
    row = Adw.SwitchRow(title=title, subtitle=subtitle, active=active)
    row.connect("notify::active", lambda r, _p: on_change(r.get_active()))
    return row


class PreferencesDialog(Adw.PreferencesDialog):
    def __init__(self, prefs: Preferences, sources: dict[str, str], fx: Rates | None,
                 on_change: Callable[[], None], on_rescan: Callable[[], None]):
        super().__init__(title=_("Preferences"))
        self.prefs = prefs
        self.fx = fx
        self.on_change = on_change
        self.on_rescan = on_rescan
        self.sources = sources
        self.pages: list[Adw.PreferencesPage] = []
        self._build()

    def _build(self, show: str | None = None) -> None:
        for page in self.pages:
            self.remove(page)
        self.pages = [self._general(), self._panel(), self._money(), self._providers(self.sources), self._character()]
        for page in self.pages:
            self.add(page)
        if show:
            self.set_visible_page_name(show)

    def _set_currency(self, code: str) -> None:
        """Amounts are shown in the currency, so the Money page is rebuilt at the new rate."""
        self._set("currency", code)
        GLib.idle_add(lambda: (self._build("money"), False)[1])

    def _set(self, name: str, value) -> None:
        setattr(self.prefs, name, value)
        self.prefs.save()
        self.on_change()

    def _general(self) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("General"), icon_name="preferences-system-symbolic")
        look = Adw.PreferencesGroup()
        names = {"none": _("None"), "today_cost": _("Today's cost"), "week_cost": _("This week's cost"),
                 "today_tokens": _("Today's tokens")}
        look.add(combo(_("Top bar text"), [(k, names[k]) for k in MENU_TEXTS], self.prefs.menu_text,
                       lambda v: self._set("menu_text", v)))
        look.add(combo(_("Window opens on"), [(k, _(PERIOD_NAMES[k])) for k in PERIOD_IDS], self.prefs.default_period,
                       lambda v: self._set("default_period", v)))
        look.add(combo(_("Language"), [("system", _("System")), ("en", "English"), ("tr", "Türkçe")],
                       self.prefs.language, lambda v: self._set("language", v)))
        page.add(look)

        run = Adw.PreferencesGroup()
        run.add(switch(_("Launch at login"), autostart.enabled(), autostart.set_enabled))
        run.add(switch(_("Keep running in the tray"), self.prefs.run_in_background,
                       lambda v: self._set("run_in_background", v),
                       _("Closing the window leaves the tray icon.")))
        page.add(run)

        data = Adw.PreferencesGroup(description=_("Logs are read on this computer only. The price list is the only "
                                                  "download, and it can be turned off."))
        data.add(switch(_("Update prices daily from models.dev"), self.prefs.refresh_prices,
                        lambda v: self._set("refresh_prices", v)))
        rescan = Adw.ButtonRow(title=_("Rescan all logs…")) if hasattr(Adw, "ButtonRow") else None
        if rescan:
            rescan.connect("activated", lambda *_a: self._confirm_rescan())
            data.add(rescan)
        else:
            row = Adw.ActionRow(title=_("Usage ledger"))
            button = Gtk.Button(label=_("Rescan all logs…"), valign=Gtk.Align.CENTER)
            button.connect("clicked", lambda *_a: self._confirm_rescan())
            row.add_suffix(button)
            data.add(row)
        page.add(data)
        page.add(self._updates_group())
        return page

    def _updates_group(self) -> Adw.PreferencesGroup:
        group = Adw.PreferencesGroup(title=_("Updates"),
                                     description=_("Checks GitHub Releases only when you click."))
        row = Adw.ActionRow(title=_("Version {v}").format(v=__version__))
        controls = Gtk.Box(spacing=6, valign=Gtk.Align.CENTER)
        spinner = Gtk.Spinner(visible=False)
        download_btn = Gtk.Button(label=_("Download"), visible=False, css_classes=["suggested-action"])
        check_btn = Gtk.Button(label=_("Check for updates"))
        controls.append(spinner)
        controls.append(download_btn)
        controls.append(check_btn)
        row.add_suffix(controls)

        target_url = [""]

        def open_download(*_a):
            if target_url[0]:
                Gio.AppInfo.launch_default_for_uri(target_url[0], None)

        download_btn.connect("clicked", open_download)

        def finish(state: str, rel):
            spinner.stop()
            spinner.set_visible(False)
            check_btn.set_sensitive(True)
            for cls in ("status-ok", "status-accent", "status-bad"):
                row.remove_css_class(cls)
            if state == "available" and rel is not None:
                target_url[0] = update_check.download_url(rel)
                row.set_subtitle(_("Version {v} is available").format(v=rel.version))
                row.add_css_class("status-accent")
                download_btn.set_visible(True)
                check_btn.set_label(_("Check again"))
            elif state == "up_to_date":
                download_btn.set_visible(False)
                row.set_subtitle(_("You have the latest version."))
                row.add_css_class("status-ok")
                check_btn.set_label(_("Check again"))
            else:
                download_btn.set_visible(False)
                row.set_subtitle(_("Could not check for updates."))
                row.add_css_class("status-bad")
                check_btn.set_label(_("Try again"))
            return False

        def start(*_a):
            check_btn.set_sensitive(False)
            download_btn.set_visible(False)
            spinner.set_visible(True)
            spinner.start()
            row.set_subtitle(_("Checking…"))

            def worker():
                state, rel = update_check.check_latest(__version__)
                GLib.idle_add(finish, state, rel)

            threading.Thread(target=worker, daemon=True).start()

        check_btn.connect("clicked", start)
        group.add(row)
        return group

    def _confirm_rescan(self):
        dialog = Adw.AlertDialog(heading=_("Rescan all logs?"),
                                 body=_("The ledger is rebuilt from the logs on disk. Days whose logs were deleted are lost."))
        dialog.add_response("cancel", _("Cancel"))
        dialog.add_response("rescan", _("Rescan"))
        dialog.set_response_appearance("rescan", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.connect("response", lambda _d, r: self.on_rescan() if r == "rescan" else None)
        dialog.present(self)

    def _providers(self, sources: dict[str, str]) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("Providers"), icon_name="view-list-symbolic")
        group = Adw.PreferencesGroup(description=_("Only token counts and timestamps are read, never prompts or replies."))
        status = {"ok": _("Found"), "partial": _("Found, some records skipped"),
                  "missing": _("Not installed"), "disabled": _("Off")}
        for pid in fmt.PROVIDERS:
            def toggle(on: bool, pid=pid):
                disabled = set(self.prefs.disabled)
                disabled.discard(pid) if on else disabled.add(pid)
                self._set("disabled", sorted(disabled))
            group.add(switch(fmt.provider_name(pid), pid not in self.prefs.disabled, toggle,
                             status.get(sources.get(pid, ""), sources.get(pid, ""))))
        page.add(group)
        return page

    def _character(self) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("Character"), icon_name="face-smile-symbolic")
        group = Adw.PreferencesGroup()
        names = {
            "auto": _("Auto (Active AI)"),
            "bit": "Bit",
            "unicode": "Unicode",
            "helix": _("Helix"),
            "levitate": _("Levitate"),
            "spark": _("Spark"),
            "orbit": _("Orbit"),
            "bars": _("Bars"),
            "none": _("None"),
        }
        group.add(combo(_("Character"), [(k, names[k]) for k in CHARACTERS], self.prefs.character,
                        lambda v: self._set("character", v)))
        group.add(switch(_("Colour follows the working AI"), self.prefs.color_by_provider,
                         lambda v: self._set("color_by_provider", v)))
        group.add(switch(_("Show status words"), self.prefs.show_working_text,
                         lambda v: self._set("show_working_text", v)))
        group.add(switch(_("Show elapsed timer"), self.prefs.show_working_timer,
                         lambda v: self._set("show_working_timer", v)))
        sounds = {"off": _("Off"), "every_turn": _("Every turn"), "long_turns": _("Turns longer than 2 minutes")}
        group.add(combo(_("Sound when a turn ends"), [(k, sounds[k]) for k in SOUNDS], self.prefs.sound,
                        lambda v: self._set("sound", v)))
        page.add(group)
        return page

    def _panel(self) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("Panel"), icon_name="view-grid-symbolic")
        extras = Adw.PreferencesGroup(title=_("Extra sections"),
                                      description=_("Off by default, so the window stays simple."))
        for name, title, subtitle in (
            ("show_provider_details", _("Tool details"), _("Click a tool for tokens by kind, sessions and 30 days.")),
            ("show_projects", _("Projects"), _("The period's most expensive project folders.")),
            ("show_last30", _("30-day period"), _("Adds 30d to the period picker.")),
            ("show_coverage", _("Log coverage"), _("How many log files each tool has here.")),
        ):
            extras.add(switch(title, getattr(self.prefs, name), lambda v, n=name: self._set(n, v), subtitle))
        page.add(extras)
        limits = Adw.PreferencesGroup(title=_("Limits"), description=_(
            "Limits are not in the logs, so this is the one part that goes online. It reads the sign-in "
            "Claude Code (.credentials.json) and Codex (auth.json) saved, without changing or keeping it, and "
            "sends it only to their own usage endpoints, api.anthropic.com and chatgpt.com. Antigravity is asked "
            "through its CLI (agy /usage), only when its Google sign-in is saved."))
        limits.add(switch(_("Show subscription limits"), self.prefs.show_quotas,
                          lambda v: self._set("show_quotas", v),
                          _("Session, week and month windows, every 15 minutes.")))
        page.add(limits)
        return page

    def _money(self) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("Money"), icon_name="emblem-documents-symbolic", name="money")
        currency = Adw.PreferencesGroup(title=_("Currency"), description=_(
            "Rates are the European Central Bank's, via frankfurter.dev, fetched once a day. "
            "Costs are still worked out in US dollars."))
        currency.add(combo(_("Show costs in"), [(c, c) for c in CURRENCIES], self.prefs.currency,
                           self._set_currency))
        currency.add(switch(_("Download rates daily"), self.prefs.fetch_rates, lambda v: self._set("fetch_rates", v)))
        rate = Adw.SpinRow.new_with_range(0, 100000, 0.01)
        rate.set_digits(4)
        rate.set_title(_("Rate"))
        rate.set_subtitle(self._rate_status())
        rate.set_value(self.prefs.manual_rates.get(self.prefs.currency, 0))

        def rate_changed(r, _p):
            rates = dict(self.prefs.manual_rates)
            if r.get_value() > 0:
                rates[self.prefs.currency] = r.get_value()
            else:
                rates.pop(self.prefs.currency, None)
            self._set("manual_rates", rates)
            r.set_subtitle(self._rate_status())
        rate.connect("notify::value", rate_changed)
        currency.add(rate)
        page.add(currency)

        budget = Adw.PreferencesGroup(title=_("Budget"), description=_(
            "A notification when you get close to a limit and when you reach it, once a day or month. "
            "Leave empty for none."))
        budget.add(self._amount(_("Daily limit"), "daily_budget"))
        budget.add(self._amount(_("Monthly limit"), "monthly_budget"))
        page.add(budget)

        plans = Adw.PreferencesGroup(title=_("Plans"), description=_(
            "Monthly fees you pay. The window compares them with the API value of your usage."))
        for pid, name in (("claude", "Claude"), ("codex", "ChatGPT"), ("antigravity", "Google AI")):
            plans.add(self._amount(name, "subscriptions", pid))
        page.add(plans)
        return page

    def _rate_status(self) -> str:
        code = self.prefs.currency
        if code == "USD":
            return _("Costs are in US dollars.")
        if self.prefs.manual_rates.get(code):
            return _("Typed in by hand")
        if self.fx and code in self.fx.rates:
            return _("1 USD = {rate} {code} · {date}").format(rate=f"{self.fx.rates[code]:.2f}", code=code,
                                                               date=self.fx.date)
        return _("No rate yet: costs stay in USD")

    def _amount(self, title: str, name: str, key: str | None = None) -> Adw.SpinRow:
        """A USD amount edited in the chosen currency."""
        cur = self.prefs.display(self.fx)
        row = Adw.SpinRow.new_with_range(0, 1_000_000, 1)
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
            if value > 0:
                subs[key] = value
            else:
                subs.pop(key, None)
            self._set(name, subs)
        row.connect("notify::value", changed)
        return row
