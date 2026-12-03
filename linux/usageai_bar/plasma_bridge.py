"""Local Unix-socket bridge between usageai-core and the KDE Plasma 6 widget.

Runs a single background `usageai-core watch` process per user, maintains the
same formatted state and preferences as the GTK app, and exposes a blocking
long-poll (`wait`) plus preference commands over an AF_UNIX socket.
"""

from __future__ import annotations

import errno
import fcntl
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
from datetime import date, datetime
from pathlib import Path

from . import fmt
from .config import CHARACTERS, MENU_TEXTS, SOUNDS, Preferences
from .core import find_core
from .i18n import _, decimal, language, set_language
from .model import PERIOD_IDS, LiveSession, Period, Problem, Snapshot, TurnDone, parse_event

INK_HEX = "#F6F5F4"
COLOR_HEX = {
    "claude": "#D97757",
    "codex": "#7A8CFF",
    "antigravity": "#5FBF7A",
    "gemini": "#6BA8FF",
}
PERIOD_NAMES = {"today": "Today", "week": "Week", "month": "Month", "year": "Year", "all": "All"}
UI_STRING_KEYS = (
    "Today", "Week", "Month", "Year", "All",
    "API equivalent", "Estimated from list prices, not a bill.",
    "Reading your logs…", "No usage in this period.", "Now",
    "Preferences", "General", "Providers", "Character", "Plans",
    "Top bar text", "None", "Today's cost", "This week's cost", "Today's tokens",
    "Window opens on", "Language", "System",
    "Update prices daily from models.dev",
    "Logs are read on this computer only. The price list is the only download, and it can be turned off.",
    "Rescan all logs…", "Rescan all logs?",
    "The ledger is rebuilt from the logs on disk. Days whose logs were deleted are lost.",
    "Cancel", "Rescan",
    "Only token counts and timestamps are read, never prompts or replies.",
    "Found", "Not installed", "Off",
    "Orbit", "Bars", "Colour follows the working AI",
    "Sound when a turn ends", "Every turn", "Turns longer than 2 minutes",
    "Monthly fees you pay. The window compares them with the API value of your usage.",
    "USD per month",
)
IDLE_SHUTDOWN_S = 120.0
DEFAULT_WAIT_TIMEOUT_S = 25.0


def runtime_dir() -> Path:
    """Private per-user runtime directory for the bridge socket and lockfile."""
    base = os.environ.get("XDG_RUNTIME_DIR")
    if base:
        return Path(base) / "usageai-bar"
    return Path(f"/tmp/usageai-bar-{os.getuid()}")


def socket_path() -> Path:
    return runtime_dir() / "plasma-bridge.sock"


def lock_path() -> Path:
    return runtime_dir() / "plasma-bridge.lock"


def _money(v: float) -> str:
    return fmt.money(v, decimal())


def _tokens(n: int) -> str:
    return fmt.tokens(n, decimal())


def _duration(s: int) -> str:
    return fmt.duration(s, _("h"), _("m"))


def _menu_text(prefs: Preferences, snapshot: Snapshot | None) -> str:
    if not snapshot:
        return ""
    today = snapshot.periods.get("today")
    week = snapshot.periods.get("week")
    return {
        "today_cost": _money(today.cost) if today else "",
        "week_cost": _money(week.cost) if week else "",
        "today_tokens": _tokens(today.tokens.total) if today else "",
    }.get(prefs.menu_text, "")


def _period_payload(
    pid: str,
    period: Period,
    snapshot: Snapshot,
    prefs: Preferences,
    today: date,
) -> dict:
    parts = [
        f"{_tokens(period.tokens.total)} {_('tokens')}",
        _duration(period.active_s),
        (_("{n} session") if period.sessions == 1 else _("{n} sessions")).format(n=period.sessions),
    ]
    if snapshot.scan_state == "scanning":
        parts.append(_("Scanning {p}%").format(p=int(snapshot.scan_progress * 100)))

    providers = []
    for p in period.by_provider:
        if p.cost == 0 and p.unpriced_tokens > 0:
            cost_text = _("no price")
        else:
            cost_text = "~" + _money(p.cost) + ("+" if p.unpriced_tokens > 0 else "")
        providers.append({
            "id": p.id,
            "name": fmt.provider_name(p.id),
            "color": COLOR_HEX.get(p.id, "#999999"),
            "cost_text": cost_text,
            "tokens_text": _tokens(p.tokens.total),
            "duration_text": _duration(p.active_s),
            "share": p.share,
            "tooltip": _("Top model: {m}").format(m=p.top_model) if p.top_model else "",
        })

    missing = [
        fmt.provider_name(pid_name)
        for pid_name in fmt.PROVIDERS
        if pid_name not in prefs.disabled
        and snapshot.sources.get(pid_name) not in (None, "ok")
        and not any(p.id == pid_name for p in period.by_provider)
    ]

    bars = fmt.bars(pid, snapshot.daily, today)
    axis_label = ""
    if bars:
        fmt_str = "%b %y" if len(bars[0].key) == 7 else "%d %b"
        axis_label = f"{bars[0].day.strftime(fmt_str)}  —  {bars[-1].day.strftime(fmt_str)}"

    bar_items = []
    for bar in bars:
        when = bar.day.strftime("%B %Y") if len(bar.key) == 7 else bar.day.strftime("%a %d %b")
        segments = [
            {"id": p, "color": COLOR_HEX.get(p, "#999999"), "cost": bar.costs.get(p, 0.0)}
            for p in fmt.PROVIDERS
            if bar.costs.get(p, 0.0) > 0
        ]
        bar_items.append({
            "key": bar.key,
            "total_cost": bar.cost,
            "hover_text": f"{when}   ~{_money(bar.cost)} · {_tokens(sum(bar.tokens.values()))}",
            "segments": segments,
        })

    fee = fmt.subscription_fee(prefs.monthly_subscription, period.start, today)
    value_text = ""
    if fee > 0:
        mult = period.cost / fee
        mult_str = (f"{mult:.0f}" if mult >= 10 else f"{mult:.1f}").replace(".", decimal())
        value_text = _("Plans {fee} → {m}× value").format(fee=_money(fee), m=mult_str)

    return {
        "id": pid,
        "label": _(PERIOD_NAMES[pid]),
        "cost_text": "~" + _money(period.cost),
        "caption": "  ·  ".join(parts),
        "value_text": value_text,
        "axis_label": axis_label,
        "max_bar_cost": max((b.cost for b in bars), default=0.0) or 1.0,
        "bars": bar_items,
        "providers": providers,
        "missing_text": _("Not found: {names}").format(names=", ".join(missing)) if missing else "",
    }


def build_view_state(
    prefs: Preferences,
    snapshot: Snapshot | None,
    sessions: list[LiveSession],
    problems: dict[str, str],
    last_update: datetime | None,
    seq: int,
    hop_seq: int,
    now: datetime | None = None,
) -> dict:
    """Serialize all panel, tray, and settings state for the Plasma 6 QML frontend."""
    now = now or datetime.now().astimezone()
    today = now.date()
    working = [s for s in sessions if s.working]
    lead = max(working, key=lambda s: s.last_event_at).provider if working else "claude"
    accent_hex = COLOR_HEX.get(lead, INK_HEX) if prefs.color_by_provider else INK_HEX

    today_period = snapshot.periods.get("today") if snapshot else None
    tooltip_body = _("Today ~{cost}").format(cost=_money(today_period.cost)) if today_period else ""
    if working:
        w = working[0]
        tooltip_body = f"{tooltip_body}\n{fmt.provider_name(w.provider)} · {w.project}".strip()

    periods_out = {}
    if snapshot:
        for pid in PERIOD_IDS:
            p = snapshot.periods.get(pid)
            if p is not None:
                periods_out[pid] = _period_payload(pid, p, snapshot, prefs, today)

    live_out = [
        {
            "provider": x.provider,
            "name": fmt.provider_name(x.provider),
            "color": COLOR_HEX.get(x.provider, "#999999"),
            "project": x.project,
            "duration_text": _duration(int(max(0, (now - x.started_at).total_seconds()))),
        }
        for x in working[:3]
    ]

    unpriced_note = ""
    if snapshot and snapshot.unpriced_models:
        unpriced_note = _("No price yet for {models}; counted as tokens only.").format(
            models=", ".join(snapshot.unpriced_models)
        )

    sources_out = dict(snapshot.sources) if snapshot else {}
    provider_meta = [
        {
            "id": pid,
            "name": fmt.provider_name(pid),
            "color": COLOR_HEX.get(pid, "#999999"),
            "enabled": pid not in prefs.disabled,
            "status": sources_out.get(pid, ""),
        }
        for pid in fmt.PROVIDERS
    ]

    return {
        "seq": seq,
        "hop_seq": hop_seq,
        "lang": language(),
        "decimal": decimal(),
        "ready": bool(periods_out),
        "problem": problems.get("core", ""),
        "updated_text": _("Updated {t}").format(t=last_update.strftime("%H:%M:%S")) if last_update else "",
        "unpriced_note": unpriced_note,
        "live": live_out,
        "periods": periods_out,
        "provider_meta": provider_meta,
        "tray": {
            "working": bool(working),
            "lead": lead,
            "accent_hex": accent_hex,
            "character": prefs.character,
            "menu_text": _menu_text(prefs, snapshot),
            "tooltip_title": "UsageAI Bar",
            "tooltip_body": tooltip_body,
        },
        "prefs": {
            "menu_text": prefs.menu_text,
            "default_period": prefs.default_period if prefs.default_period in PERIOD_IDS else "today",
            "character": prefs.character,
            "color_by_provider": prefs.color_by_provider,
            "sound": prefs.sound,
            "disabled": list(prefs.disabled),
            "refresh_prices": prefs.refresh_prices,
            "subscriptions": dict(prefs.subscriptions),
            "language": prefs.language,
        },
        "strings": {k: _(k) for k in UI_STRING_KEYS},
    }


def apply_pref_update(prefs: Preferences, key: str, value) -> bool:
    """Validate and persist a single preference change; returns True if core flags changed."""
    flags_changed = False
    if key == "menu_text" and value in MENU_TEXTS:
        prefs.menu_text = value
    elif key == "default_period" and value in PERIOD_IDS:
        prefs.default_period = value
    elif key == "character" and value in CHARACTERS:
        prefs.character = value
    elif key == "color_by_provider":
        prefs.color_by_provider = bool(value)
    elif key == "sound" and value in SOUNDS:
        prefs.sound = value
    elif key == "refresh_prices":
        new_val = bool(value)
        flags_changed = new_val != prefs.refresh_prices
        prefs.refresh_prices = new_val
    elif key == "disabled" and isinstance(value, list):
        cleaned = sorted(str(x) for x in value if x in fmt.PROVIDERS)
        flags_changed = cleaned != sorted(prefs.disabled)
        prefs.disabled = cleaned
    elif key == "subscriptions" and isinstance(value, dict):
        prefs.subscriptions = {
            str(k): float(v) for k, v in value.items() if k in fmt.PROVIDERS and float(v) > 0
        }
    elif key == "language" and value in ("system", "en", "tr"):
        prefs.language = value
        set_language(value)
    else:
        return False
    prefs.save()
    return flags_changed


class BridgeServer:
    """Owns the usageai-core child process and serves state updates over AF_UNIX."""

    def __init__(self):
        self.prefs = Preferences.load()
        set_language(self.prefs.language)
        self.snapshot: Snapshot | None = None
        self.sessions: list[LiveSession] = []
        self.problems: dict[str, str] = {}
        self.last_update: datetime | None = None
        self.seq = 1
        self.hop_seq = 0
        self._cond = threading.Condition()
        self._stop_event = threading.Event()
        self._proc: subprocess.Popen | None = None
        self._proc_lock = threading.Lock()
        self._core_gen = 0
        self._last_client = time.monotonic()
        self._binary = find_core()
        if not self._binary:
            self.problems["core"] = _("usageai-core was not found.")

    def start_core(self, extra_flags: list[str] | None = None) -> None:
        if not self._binary:
            return
        with self._proc_lock:
            self._core_gen += 1
            gen = self._core_gen
            self._stop_core_locked()
        threading.Thread(
            target=self._core_supervisor,
            args=(gen, self.prefs.core_flags() + (extra_flags or [])),
            daemon=True,
        ).start()

    def _stop_core_locked(self) -> None:
        proc = self._proc
        self._proc = None
        if proc is not None:
            try:
                if proc.stdin:
                    proc.stdin.close()
            except OSError:
                pass
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()

    def _core_supervisor(self, gen: int, flags: list[str]) -> None:
        delay = 2
        extra_once = list(flags)
        while not self._stop_event.is_set():
            with self._proc_lock:
                if gen != self._core_gen:
                    return
                argv = [self._binary, "watch", "--exit-on-eof", *extra_once]
                extra_once = self.prefs.core_flags()
                try:
                    proc = subprocess.Popen(
                        argv,
                        stdin=subprocess.PIPE,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.DEVNULL,
                        text=True,
                        encoding="utf-8",
                        errors="replace",
                    )
                    self._proc = proc
                except OSError as exc:
                    with self._cond:
                        self.problems["core"] = str(exc)
                        self.seq += 1
                        self._cond.notify_all()
                    proc = None

            if proc is not None and proc.stdout is not None:
                try:
                    for line in proc.stdout:
                        if self._stop_event.is_set():
                            break
                        ev = parse_event(line)
                        if ev is not None:
                            delay = 2
                            self._on_event(ev)
                finally:
                    proc.stdout.close()
                rc = proc.wait()
                with self._proc_lock:
                    if gen != self._core_gen or self._stop_event.is_set():
                        return
                    self._proc = None
                with self._cond:
                    self.problems["core"] = f"usageai-core exited ({rc})"
                    self.seq += 1
                    self._cond.notify_all()

            if self._stop_event.wait(delay):
                return
            delay = min(delay * 2, 60)

    def _on_event(self, event) -> None:
        with self._cond:
            if isinstance(event, Snapshot):
                self.snapshot = event
                self.last_update = datetime.now()
                if event.scan_state == "ready":
                    self.problems.pop("core", None)
            elif isinstance(event, list):
                self.sessions = event
            elif isinstance(event, TurnDone):
                self.hop_seq += 1
                self._maybe_play_sound(event)
            elif isinstance(event, Problem):
                self.problems[event.source] = event.message
            self.seq += 1
            self._cond.notify_all()

    def _maybe_play_sound(self, done: TurnDone) -> None:
        play = self.prefs.sound == "every_turn" or (
            self.prefs.sound == "long_turns" and done.duration_s >= 120
        )
        if play and shutil.which("canberra-gtk-play"):
            try:
                subprocess.Popen(
                    ["canberra-gtk-play", "--id=complete"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except OSError:
                pass

    def snapshot_json(self) -> str:
        with self._cond:
            payload = build_view_state(
                self.prefs,
                self.snapshot,
                self.sessions,
                self.problems,
                self.last_update,
                self.seq,
                self.hop_seq,
            )
            return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))

    def _handle_client(self, conn: socket.socket) -> None:
        try:
            conn.settimeout(35.0)
            buf = b""
            while b"\n" not in buf and len(buf) < 65536:
                chunk = conn.recv(4096)
                if not chunk:
                    break
                buf += chunk
            line = buf.split(b"\n", 1)[0].decode("utf-8", errors="replace").strip()
            req = json.loads(line) if line else {"cmd": "get"}
            cmd = req.get("cmd", "get")
            self._last_client = time.monotonic()

            if cmd == "ping":
                conn.sendall(b'{"ok":true}\n')
                return

            if cmd == "set":
                with self._cond:
                    flags_changed = apply_pref_update(self.prefs, str(req.get("key", "")), req.get("value"))
                    self.seq += 1
                    self._cond.notify_all()
                if flags_changed:
                    self.start_core()
            elif cmd == "rescan":
                self.start_core(["--rescan"])
            elif cmd == "wait":
                since = int(req.get("since", 0))
                timeout = min(max(float(req.get("timeout", DEFAULT_WAIT_TIMEOUT_S)), 1.0), 30.0)
                deadline = time.monotonic() + timeout
                with self._cond:
                    while self.seq == since and not self._stop_event.is_set():
                        rem = deadline - time.monotonic()
                        if rem <= 0:
                            break
                        self._cond.wait(timeout=rem)
            conn.sendall((self.snapshot_json() + "\n").encode("utf-8"))
        except (OSError, ValueError):
            pass
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def _idle_watchdog(self) -> None:
        while not self._stop_event.wait(10.0):
            with self._cond:
                has_working = any(s.working for s in self.sessions)
            if time.monotonic() - self._last_client > IDLE_SHUTDOWN_S:
                self._stop_event.set()
                with self._cond:
                    self._cond.notify_all()
                return
            if has_working:
                with self._cond:
                    self.seq += 1
                    self._cond.notify_all()

    def serve(self) -> int:
        rdir = runtime_dir()
        rdir.mkdir(parents=True, exist_ok=True)
        os.chmod(rdir, 0o700)
        lfile = open(lock_path(), "w", encoding="utf-8")
        try:
            fcntl.flock(lfile.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            lfile.close()
            return 0

        sock_file = socket_path()
        sock_file.unlink(missing_ok=True)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(str(sock_file))
        os.chmod(sock_file, 0o600)
        srv.listen(16)
        srv.settimeout(1.0)

        self.start_core()
        threading.Thread(target=self._idle_watchdog, daemon=True).start()
        try:
            while not self._stop_event.is_set():
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                threading.Thread(target=self._handle_client, args=(conn,), daemon=True).start()
        finally:
            self._stop_event.set()
            with self._proc_lock:
                self._stop_core_locked()
            srv.close()
            sock_file.unlink(missing_ok=True)
            lfile.close()
        return 0


def _request(payload: dict, timeout: float = 35.0) -> str:
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.settimeout(timeout)
    sock.connect(str(socket_path()))
    sock.sendall((json.dumps(payload) + "\n").encode("utf-8"))
    chunks = []
    while True:
        data = sock.recv(65536)
        if not data:
            break
        chunks.append(data)
        if b"\n" in data:
            break
    sock.close()
    return b"".join(chunks).decode("utf-8", errors="replace").strip()


def ensure_bridge() -> None:
    try:
        _request({"cmd": "ping"}, timeout=1.0)
        return
    except OSError:
        pass
    pkg_parent = str(Path(__file__).resolve().parents[1])
    env = dict(os.environ)
    old_pp = env.get("PYTHONPATH", "")
    env["PYTHONPATH"] = f"{pkg_parent}:{old_pp}" if old_pp else pkg_parent
    subprocess.Popen(
        [sys.executable, "-m", "usageai_bar.plasma_bridge", "serve"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        env=env,
    )
    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        try:
            _request({"cmd": "ping"}, timeout=0.5)
            return
        except OSError as exc:
            if exc.errno not in (errno.ENOENT, errno.ECONNREFUSED):
                time.sleep(0.05)
            else:
                time.sleep(0.05)


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    cmd = args[0] if args else "get"
    if cmd == "serve":
        return BridgeServer().serve()
    if cmd == "wait":
        since = int(args[1]) if len(args) > 1 else 0
        ensure_bridge()
        print(_request({"cmd": "wait", "since": since, "timeout": DEFAULT_WAIT_TIMEOUT_S}))
        return 0
    if cmd == "get":
        ensure_bridge()
        print(_request({"cmd": "get"}))
        return 0
    if cmd == "set" and len(args) >= 3:
        key, raw_val = args[1], args[2]
        val = json.loads(raw_val)
        ensure_bridge()
        print(_request({"cmd": "set", "key": key, "value": val}))
        return 0
    if cmd == "rescan":
        ensure_bridge()
        print(_request({"cmd": "rescan"}))
        return 0
    print("usage: plasma_bridge [serve|get|wait <seq>|set <key> <json>|rescan]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
