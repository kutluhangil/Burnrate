"""Runs `usageai-core watch` as a child process and delivers its events on the GLib main loop.

The child reads a pipe on stdin and exits when it closes, so it never outlives the app.
If it stops unexpectedly it is restarted with a growing delay (2 s … 60 s).
"""

from __future__ import annotations

import os
import shutil
from collections.abc import Callable
from pathlib import Path

from gi.repository import Gio, GLib

from .model import Event, Problem, parse_event


def find_core() -> str | None:
    """USAGEAI_CORE, the packaged binary, a repo build, then PATH."""
    candidates = [
        os.environ.get("USAGEAI_CORE", ""),
        "/usr/lib/usageai-bar/usageai-core",
        str(Path(__file__).resolve().parents[2] / "core" / "bin" / "usageai-core"),
    ]
    for c in candidates:
        if c and os.access(c, os.X_OK):
            return c
    return shutil.which("usageai-core")


class CoreProcess:
    def __init__(self, binary: str, on_event: Callable[[Event], None]):
        self.binary = binary
        self.on_event = on_event
        self._proc: Gio.Subprocess | None = None
        self._stream: Gio.DataInputStream | None = None
        self._cancel: Gio.Cancellable | None = None
        self._flags: list[str] = []
        self._delay = 2
        self._stopping = False

    def start(self, flags: list[str]) -> None:
        self.stop()
        self._flags = flags
        self._stopping = False
        self._launch()

    def stop(self) -> None:
        self._stopping = True
        if self._cancel:
            self._cancel.cancel()
        if self._proc:
            try:
                self._proc.get_stdin_pipe().close()
            except GLib.Error:
                pass
            self._proc.force_exit()
        self._proc = self._stream = self._cancel = None

    def _launch(self) -> None:
        argv = [self.binary, "watch", "--exit-on-eof", *self._flags]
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
        self.on_event(Problem("core", f"usageai-core exited ({proc.get_exit_status()})"))
        self._schedule_restart()

    def _schedule_restart(self) -> None:
        delay, self._delay = self._delay, min(self._delay * 2, 60)

        def again():
            if not self._stopping and self._proc is None:
                self._launch()
            return False

        GLib.timeout_add_seconds(delay, again)
