"""Runs `burnrate-core watch` as a child process and delivers its events on the GLib main loop.

The child reads a pipe on stdin and exits when it closes, so it never outlives the app.
If it stops unexpectedly it is restarted with a growing delay (2 s … 60 s).
"""

from __future__ import annotations

import os
import shutil
import signal
import time
from collections.abc import Callable
from pathlib import Path

from gi.repository import Gio, GLib

from .model import Event, Problem, parse_event


def find_core() -> str | None:
    """BURNRATE_CORE, the packaged binary, a repo build, then PATH."""
    candidates = [
        os.environ.get("BURNRATE_CORE", ""),
        "/usr/lib/burnrate/burnrate-core",
        str(Path(__file__).resolve().parents[2] / "core" / "bin" / "burnrate-core"),
    ]
    for c in candidates:
        if c and os.access(c, os.X_OK):
            return c
    return shutil.which("burnrate-core")


class CoreProcess:
    def __init__(self, binary: str, on_event: Callable[[Event], None]):
        self.binary = binary
        self.on_event = on_event
        self._proc: Gio.Subprocess | None = None
        self._stream: Gio.DataInputStream | None = None
        self._cancel: Gio.Cancellable | None = None
        self._flags: list[str] = []
        self._delay = 2
        self._retry_id = 0
        self._stopping = False

    def start(self, flags: list[str], one_shot: list[str] | tuple[str, ...] = ()) -> None:
        self.stop()
        self._flags = list(flags)
        self._delay = 2
        self._stopping = False
        self._launch(list(one_shot))

    def stop(self, wait: bool = False) -> None:
        self._stopping = True
        if self._retry_id:
            GLib.source_remove(self._retry_id)
            self._retry_id = 0
        if self._cancel:
            self._cancel.cancel()
        proc = self._proc
        self._proc = self._stream = self._cancel = None
        if proc:
            try:
                proc.get_stdin_pipe().close()
            except GLib.Error:
                pass
            try:
                proc.send_signal(signal.SIGTERM)
            except GLib.Error:
                pass
            if wait:
                deadline = time.monotonic() + 1.5
                ctx = GLib.MainContext.default()
                while proc.get_identifier() is not None and time.monotonic() < deadline:
                    ctx.iteration(False)
                    time.sleep(0.02)
                if proc.get_identifier() is not None:
                    proc.force_exit()
            else:
                GLib.timeout_add(1500, lambda p=proc: (p.force_exit() if p.get_identifier() is not None else None) or False)

    def _launch(self, extra: list[str] | None = None) -> None:
        argv = [self.binary, "watch", "--exit-on-eof", *self._flags, *(extra or ())]
        try:
            proc = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDIN_PIPE | Gio.SubprocessFlags.STDOUT_PIPE
                                      | Gio.SubprocessFlags.STDERR_SILENCE)
        except GLib.Error as e:
            self.on_event(Problem("core", e.message))
            self._schedule_restart()
            return
        self._proc = proc
        self._cancel = Gio.Cancellable()
        self._stream = Gio.DataInputStream.new(proc.get_stdout_pipe())
        self._stream.set_buffer_size(1 << 20)
        self._read_next(proc)
        proc.wait_async(None, self._exited)

    def _read_next(self, proc: Gio.Subprocess) -> None:
        if self._stream and proc is self._proc:
            self._stream.read_line_async(GLib.PRIORITY_DEFAULT, self._cancel, self._line, proc)

    def _line(self, stream: Gio.DataInputStream, result: Gio.AsyncResult, proc: Gio.Subprocess) -> None:
        try:
            line, _length = stream.read_line_finish_utf8(result)
        except GLib.Error:
            return
        if line is None:
            return
        event = parse_event(line)
        if event is not None:
            self._delay = 2
            self.on_event(event)
        self._read_next(proc)

    def _exited(self, proc: Gio.Subprocess, result: Gio.AsyncResult) -> None:
        try:
            proc.wait_finish(result)
        except GLib.Error:
            pass
        if proc is not self._proc or self._stopping:
            return
        self._proc = None
        if proc.get_if_exited():
            detail = f"burnrate-core exited ({proc.get_exit_status()})"
        else:
            detail = f"burnrate-core killed by signal {proc.get_term_sig()}"
        self.on_event(Problem("core", detail))
        self._schedule_restart()

    def _schedule_restart(self) -> None:
        if self._retry_id:
            GLib.source_remove(self._retry_id)
        delay, self._delay = self._delay, min(self._delay * 2, 60)

        def again():
            self._retry_id = 0
            if not self._stopping and self._proc is None:
                self._launch()
            return False

        self._retry_id = GLib.timeout_add_seconds(delay, again)
