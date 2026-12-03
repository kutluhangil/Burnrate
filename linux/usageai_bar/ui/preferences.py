"""Preferences: General, Providers, Character and Plans, the same as the macOS settings."""

from __future__ import annotations

from collections.abc import Callable

from gi.repository import Adw, Gtk

from .. import autostart, fmt
from ..config import CHARACTERS, MENU_TEXTS, SOUNDS, Preferences
from ..i18n import _
from ..model import PERIOD_IDS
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
    def __init__(self, prefs: Preferences, sources: dict[str, str], on_change: Callable[[], None],
                 on_rescan: Callable[[], None]):
        super().__init__(title=_("Preferences"))
        self.prefs = prefs
        self.on_change = on_change
        self.on_rescan = on_rescan
        self.add(self._general())
        self.add(self._providers(sources))
        self.add(self._character())
        self.add(self._plans())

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
        return page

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
        status = {"ok": _("Found"), "missing": _("Not installed"), "disabled": _("Off")}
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
        names = {"bit": "Bit", "orbit": _("Orbit"), "bars": _("Bars"), "none": _("None")}
        group.add(combo(_("Character"), [(k, names[k]) for k in CHARACTERS], self.prefs.character,
                        lambda v: self._set("character", v)))
        group.add(switch(_("Colour follows the working AI"), self.prefs.color_by_provider,
                         lambda v: self._set("color_by_provider", v)))
        sounds = {"off": _("Off"), "every_turn": _("Every turn"), "long_turns": _("Turns longer than 2 minutes")}
        group.add(combo(_("Sound when a turn ends"), [(k, sounds[k]) for k in SOUNDS], self.prefs.sound,
                        lambda v: self._set("sound", v)))
        page.add(group)
        return page

    def _plans(self) -> Adw.PreferencesPage:
        page = Adw.PreferencesPage(title=_("Plans"), icon_name="emblem-documents-symbolic")
        group = Adw.PreferencesGroup(description=_("Monthly fees you pay. The window compares them with the API value "
                                                   "of your usage."))
        for pid, name in (("claude", "Claude"), ("codex", "ChatGPT"), ("antigravity", "Google AI")):
            row = Adw.SpinRow.new_with_range(0, 2000, 1)
            row.set_title(name)
            row.set_subtitle(_("USD per month"))
            row.set_value(self.prefs.subscriptions.get(pid, 0))

            def changed(r, _p, pid=pid):
                subs = dict(self.prefs.subscriptions)
                if r.get_value() > 0:
                    subs[pid] = r.get_value()
                else:
                    subs.pop(pid, None)
                self._set("subscriptions", subs)
            row.connect("notify::value", changed)
            group.add(row)
        page.add(group)
        return page
