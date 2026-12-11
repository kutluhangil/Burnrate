"""First run: four short steps on the DotTiles sand, as on Windows and the Mac. What Burnrate is,
the tools found here, where limits come from, and a few choices."""

from __future__ import annotations

from collections.abc import Callable

from gi.repository import Adw, Gtk

from .. import autostart, fmt
from ..board import ORDER
from ..config import CURRENCIES, Preferences
from ..i18n import _, decimal
from .widgets import DotMatrix, label, mark


class WelcomeWindow(Adw.Window):
    def __init__(self, app, prefs: Preferences, tray_available: bool, on_done: Callable[[], None] | None,
                 state=None, on_statusline: Callable[[str], None] | None = None):
        super().__init__(application=app, title="Burnrate", default_width=480, default_height=600,
                         resizable=False, css_classes=["dottiles-ground"])
        self.prefs = prefs
        self.state = state
        self.on_statusline = on_statusline or (lambda _arg: None)
        self._on_done = on_done
        self.step = 0

        self.autostart_row = Adw.SwitchRow(title=_("Launch at login"),
                                           subtitle=_("Start quietly in the tray when you sign in."),
                                           active=autostart.enabled())
        self.autostart_row.connect("notify::active", lambda r, _p: autostart.set_enabled(r.get_active()))
        self.tray_row = Adw.ActionRow(title=_("Tray"))
        self._tray_icon = Gtk.Image()
        self.tray_row.add_suffix(self._tray_icon)
        self.set_tray_available(tray_available)

        self.stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.SLIDE_LEFT_RIGHT, vexpand=True)
        self.steps = [self._intro(), self._tools(), self._limits(), self._choices()]
        for page in self.steps:
            self.stack.add_child(page)
        self._data_sig = self._data_signature()

        self.pips = Gtk.Box(spacing=5, valign=Gtk.Align.CENTER, hexpand=True)
        self.back_button = Gtk.Button(label=_("Skip"))
        self.back_button.connect("clicked", lambda *_a: self._back())
        self.start_button = Gtk.Button(label=_("Next"), css_classes=["suggested-action", "pill"])
        self.start_button.connect("clicked", lambda *_a: self._next())
        bottom = Gtk.Box(spacing=8, margin_start=24, margin_end=24, margin_bottom=20)
        for w in (self.pips, self.back_button, self.start_button):
            bottom.append(w)

        body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        body.append(self.stack)
        body.append(bottom)
        view = Adw.ToolbarView(content=body)
        view.add_top_bar(Adw.HeaderBar(show_title=False))
        self.set_content(view)
        self.set_default_widget(self.start_button)
        self._show()

    # Steps ------------------------------------------------------------------------------------

    def _page(self, title: str, text: str, below: Gtk.Widget | None = None, hero: Gtk.Widget | None = None) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, margin_start=24, margin_end=24)
        for w in (hero, label(title, "welcome-title", wrap=True), label(text, "welcome-text", wrap=True), below):
            if w is not None:
                box.append(w)
        return Gtk.ScrolledWindow(child=box, hscrollbar_policy=Gtk.PolicyType.NEVER)

    def _snapshot(self):
        return self.state.snapshot if self.state else None

    def _today_text(self) -> str:
        s = self._snapshot()
        today = s.periods.get("today") if s else None
        return f"~{fmt.money(today.cost if today else 0, decimal(), self.prefs.display(s.fx if s else None))}"

    def _data_signature(self) -> tuple:
        """What the Welcome and Tools steps show; they are rebuilt only when it changes."""
        s = self._snapshot()
        if s is None:
            return (None,)
        return (s.scan_state == "ready", self._today_text(), tuple(sorted(s.sources.items())),
                tuple(sorted(s.files.items())))

    def _intro(self) -> Gtk.Widget:
        hero = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, css_classes=["hero"])
        hero.append(label(_("Today"), "dim-label"))
        hero.append(DotMatrix(self._today_text(), 7, 380))
        return self._page(_("Welcome to Burnrate"), _(
            "Burnrate reads the logs your AI coding tools already write and shows what the work would cost at API "
            "list prices, how many tokens it took and how much of your plan's limits is used. Nothing leaves this "
            "computer."), hero=hero)

    def _tools(self) -> Gtk.Widget:
        s = self._snapshot()
        sources, files = (s.sources, s.files) if s else ({}, {})
        # On a first start this window opens before the core's first scan ends: until then a tool
        # not seen yet is still being looked for, not missing.
        scanning = s is None or s.scan_state != "ready"
        rows = Gtk.ListBox(css_classes=["boxed-list"], selection_mode=Gtk.SelectionMode.NONE)
        for pid in ORDER:
            found = sources.get(pid) in ("ok", "partial")
            if found:
                subtitle, mark_text = _("Found · {n} log files").format(n=files.get(pid, 0)), "✓"
            elif scanning:
                subtitle, mark_text = _("Looking…"), "…"
            else:
                subtitle, mark_text = _("Not found on this computer"), "—"
            row = Adw.ActionRow(title=fmt.provider_name(pid), subtitle=subtitle)
            row.add_prefix(mark(pid, 16))
            row.add_suffix(label(mark_text, "ok" if found else "dim-label"))
            rows.append(row)
        return self._page(_("Tools on this computer"), _(
            "Only usage counters, model names, times and folder names are read; prompts and replies never are."), rows)

    def _limits(self) -> Gtk.Widget:
        installed = bool(self.state and (self.state.statusline or {}).get("installed"))
        rows = Gtk.ListBox(css_classes=["boxed-list"], selection_mode=Gtk.SelectionMode.NONE)
        line = Adw.ActionRow(title=_("Claude: status line"), subtitle=_("Allowed") if installed else _(
            "Claude Code passes its limits to its status line. Burnrate keeps only those numbers and runs your own "
            "status line behind it."))
        allow = Gtk.Button(label=_("Undo") if installed else _("Allow"), valign=Gtk.Align.CENTER,
                           css_classes=[] if installed else ["suggested-action"])
        allow.connect("clicked", lambda *_a: self.on_statusline("uninstall" if installed else "install"))
        line.add_suffix(allow)
        rows.append(line)
        quota = Adw.SwitchRow(title=_("Live quota over the network"), subtitle=_("Off by default"),
                              active=self.prefs.show_quotas)
        quota.connect("notify::active", lambda r, _p: self._set("show_quotas", r.get_active()))
        rows.append(quota)
        return self._page(_("Limits, measured here"), _(
            "Codex and Antigravity limits come from their own logs. For Claude, Burnrate needs one line in Claude "
            "Code's settings: the status line passes it the limits."), rows)

    def _choices(self) -> Gtk.Widget:
        rows = Gtk.ListBox(css_classes=["boxed-list"], selection_mode=Gtk.SelectionMode.NONE)
        currency = Adw.ComboRow(title=_("Show costs in"), model=Gtk.StringList.new(list(CURRENCIES)))
        currency.set_selected(CURRENCIES.index(self.prefs.currency))
        currency.connect("notify::selected", lambda r, _p: self._set("currency", CURRENCIES[r.get_selected()]))
        rows.append(currency)
        rows.append(self.autostart_row)
        rows.append(self.tray_row)
        return self._page(_("A few choices"), _("All of these stay in Settings."), rows)

    # Moving between steps ---------------------------------------------------------------------

    def _set(self, name: str, value) -> None:
        setattr(self.prefs, name, value)
        self.prefs.save()
        app = self.get_application()
        if app is not None and hasattr(app, "prefs_changed"):
            app.prefs_changed()

    def _show(self) -> None:
        self.stack.set_visible_child(self.steps[self.step])
        while pip := self.pips.get_first_child():
            self.pips.remove(pip)
        for i in range(len(self.steps)):
            self.pips.append(Gtk.Box(css_classes=["pip", "on"] if i == self.step else ["pip"]))
        last = self.step == len(self.steps) - 1
        self.start_button.set_label(_("Done") if last else _("Next"))
        self.back_button.set_label(_("Skip") if self.step == 0 else _("Back"))

    def _next(self) -> None:
        if self.step == len(self.steps) - 1:
            self.finish()
            return
        self.step += 1
        self._show()

    def _back(self) -> None:
        if self.step == 0:
            self.finish()
            return
        self.step -= 1
        self._show()

    def refresh_limits(self) -> None:
        """The status line changed: the Limits step shows its new state."""
        self._replace(2, self._limits())

    def refresh_data(self) -> None:
        """A snapshot arrived: the Welcome and Tools steps show it if what they display changed."""
        sig = self._data_signature()
        if sig == self._data_sig:
            return
        self._data_sig = sig
        self._replace(0, self._intro())
        self._replace(1, self._tools())

    def _replace(self, i: int, page: Gtk.Widget) -> None:
        """Swaps a step's page in place, without the slide between steps."""
        old, self.steps[i] = self.steps[i], page
        self.stack.add_child(page)
        transition = self.stack.get_transition_type()
        self.stack.set_transition_type(Gtk.StackTransitionType.NONE)
        self._show()
        self.stack.set_transition_type(transition)
        self.stack.remove(old)

    def set_tray_available(self, tray_available: bool) -> None:
        if tray_available:
            self.tray_row.set_subtitle(_("Ready — click the character anytime."))
            self._tray_icon.set_from_icon_name("emblem-ok-symbolic")
        else:
            self.tray_row.set_subtitle(_("Install the AppIndicator extension on GNOME for the tray icon."))
            self._tray_icon.set_from_icon_name("dialog-information-symbolic")

    def finish(self) -> None:
        self.prefs.onboarding_done = True
        self.prefs.save()
        cb, self._on_done = self._on_done, None
        self.close()
        if cb:
            cb()
