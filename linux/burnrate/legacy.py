"""Carries settings and launch-at-login over from the app's old name (UsageAI Bar), once."""

from __future__ import annotations

import os
from pathlib import Path

from . import autostart
from .config import config_dir

LEGACY_ID = "io.github.kutluhangil.UsageAIBar"


def _config_root() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"))


def migrate() -> None:
    """Move ~/.config/usageai-bar to ~/.config/burnrate when only the old one exists, and
    replace the old autostart entry with the new one so the app still starts at login."""
    old_dir, new_dir = _config_root() / "usageai-bar", config_dir()
    if old_dir.is_dir() and not new_dir.exists():
        new_dir.parent.mkdir(parents=True, exist_ok=True)
        old_dir.rename(new_dir)
    old_entry = _config_root() / "autostart" / f"{LEGACY_ID}.desktop"
    if old_entry.exists():
        old_entry.unlink()
        autostart.set_enabled(True)
