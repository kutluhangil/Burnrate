"""Renders the window, a tool page, Settings and the welcome to PNG from the shared fixture, for the
README, AppStream and a look after a change. Runs under Xvfb in the packaging image:
  docker buildx build -f linux/packaging/Dockerfile --target screenshots --output dist/linux-shots .
"""

from __future__ import annotations

import json
import sys
import traceback
from datetime import datetime, timedelta, timezone
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Graphene", "1.0")
from gi.repository import Adw, Gdk, GLib, Graphene, Gtk  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from burnrate.config import Preferences  # noqa: E402
from burnrate.i18n import set_language  # noqa: E402
from burnrate.model import LiveSession, Snapshot, parse_event  # noqa: E402
from burnrate.ui import theme  # noqa: E402
from burnrate.ui.app import State  # noqa: E402
from burnrate.ui.preferences import PreferencesDialog  # noqa: E402
from burnrate.ui.welcome import WelcomeWindow  # noqa: E402
from burnrate.ui.window import UsageWindow  # noqa: E402

FIXTURES = ROOT.parent / "core" / "testdata"


def shot(widget: Gtk.Widget, path: Path) -> None:
    w, h = widget.get_width(), widget.get_height()
    snap = Gtk.Snapshot()
    Gtk.WidgetPaintable.new(widget).snapshot(snap, w, h)
    texture = widget.get_native().get_renderer().render_texture(snap.to_node(), Graphene.Rect().init(0, 0, w, h))
    texture.save_to_png(str(path))
    print("wrote", path)


def state(lang: str) -> State:
    set_language(lang)
    prefs = Preferences(show_quotas=True, hidden_tiles=["coverage"], onboarding_done=True,
                        currency="TRY" if lang == "tr" else "USD", manual_rates={"TRY": 42.1})
    s = State(prefs)
    data = json.loads((FIXTURES / "snapshot-v1.json").read_text())
    data["periods"].setdefault("last30", data["periods"]["month"])
    s.snapshot = Snapshot.from_json(data)
    s.docker = json.loads((FIXTURES / "docker-v1.json").read_text())
    s.statusline = {"installed": True, "reading_at": (datetime.now(timezone.utc) - timedelta(minutes=3)).isoformat()}
    now = datetime.now(timezone.utc)
    s.sessions = [LiveSession("claude", "Burnrate", "working", now - timedelta(minutes=12), now, "main", "cli"),
                  LiveSession("codex", "Marble", "idle", now - timedelta(hours=1), now - timedelta(minutes=20))]
    s.quota = parse_event(json.dumps({"type": "quota", "fetched_at": now.isoformat(), "providers": [
        {"id": "codex", "state": "ok", "plan": "plus", "windows": [
            {"id": "session", "label": "5h", "used_percent": 34, "resets_at": (now + timedelta(hours=2)).isoformat()},
            {"id": "weekly", "label": "Week", "used_percent": 58, "resets_at": (now + timedelta(days=3)).isoformat()}]}]}))
    s.last_update = datetime.now()
    return s


def main(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    Adw.init()
    app = Adw.Application(application_id="io.github.kutluhangil.Burnrate.Shots")

    def activate(_app):
        theme.install(Gdk.Display.get_default())
        steps = []
        held: dict[str, object] = {}

        def build(lang: str) -> None:
            st = state(lang)  # sets the language before anything is built
            app.prefs = st.prefs
            held["state"] = st
            held["win"] = win = UsageWindow(app, st)
            win.set_default_size(400, 980)
            win.present()

        def settings(page: str) -> None:
            win = held["win"]
            if "dialog" not in held:
                win.set_default_size(820, 760)
                held["dialog"] = PreferencesDialog(held["state"], lambda: None, lambda: None)
                held["dialog"].present(win)
            held["dialog"].set_visible_page_name(page)

        def welcome() -> None:
            held.pop("dialog", None)
            held["win"].destroy()
            held["win"] = WelcomeWindow(app, held["state"].prefs, True, None, state=held["state"])
            held["win"].present()

        for lang in ("en", "tr"):
            steps += [
                (lambda lang=lang: build(lang)), None,
                (lambda lang=lang: shot(held["win"], out / f"linux-overview-{lang}.png")),
                (lambda: held["win"].open_tab("claude")), None,
                (lambda lang=lang: shot(held["win"], out / f"linux-claude-{lang}.png")),
                (lambda: settings("limits")), None,
                (lambda lang=lang: shot(held["win"], out / f"linux-settings-{lang}.png")),
                (lambda: settings("layout")),
                (lambda lang=lang: shot(held["win"], out / f"linux-layout-{lang}.png")),
                welcome, None,
                (lambda lang=lang: shot(held["win"], out / f"linux-welcome-{lang}.png")),
                (lambda: held["win"].destroy()),
            ]
        steps.append(app.quit)

        def run():
            try:
                step = steps.pop(0)
                if step is not None:  # None waits one more beat for animations to finish
                    step()
            except Exception:  # one failed shot must not hang the build
                traceback.print_exc()
            return bool(steps)
        GLib.timeout_add(900, run)
        GLib.timeout_add_seconds(120, lambda: app.quit() or False)
        app.hold()

    app.connect("activate", activate)
    app.run([])


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else "shots"))
