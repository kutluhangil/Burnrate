"""Manual update check against GitHub Releases (never called unless the user clicks)."""

from __future__ import annotations

import json
import os
import platform
import re
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass

ALLOWED_HOSTS = {"github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"}

REPOSITORY = "kutluhangil/UsageAI-Bar"
LATEST_URL = f"https://api.github.com/repos/{REPOSITORY}/releases/latest"
RELEASES_PAGE = f"https://github.com/{REPOSITORY}/releases/latest"


@dataclass(frozen=True)
class Asset:
    name: str
    url: str


@dataclass(frozen=True)
class Release:
    version: str
    page: str
    assets: tuple[Asset, ...]


def normalize_version(tag: str) -> str:
    return tag[1:] if tag.startswith(("v", "V")) else tag


def _parts(text: str) -> list[int]:
    out = []
    for part in normalize_version(text).split("."):
        m = re.match(r"^\d+", part)
        out.append(int(m.group(0)) if m else 0)
    return out


def is_newer(candidate: str, current: str) -> bool:
    a, b = _parts(candidate), _parts(current)
    for i in range(max(len(a), len(b))):
        x = a[i] if i < len(a) else 0
        y = b[i] if i < len(b) else 0
        if x != y:
            return x > y
    return False


def _is_allowed_url(url: object) -> bool:
    if not isinstance(url, str):
        return False
    parsed = urllib.parse.urlparse(url)
    return parsed.scheme == "https" and (parsed.hostname or "").lower() in ALLOWED_HOSTS


def parse(raw: str | bytes) -> Release | None:
    try:
        data = json.loads(raw)
    except (ValueError, TypeError):
        return None
    if not isinstance(data, dict):
        return None
    tag = data.get("tag_name")
    page = data.get("html_url")
    if not isinstance(tag, str) or not _is_allowed_url(page):
        return None
    assets: list[Asset] = []
    for item in data.get("assets") or []:
        if not isinstance(item, dict):
            continue
        name, url = item.get("name"), item.get("browser_download_url")
        if isinstance(name, str) and _is_allowed_url(url):
            assets.append(Asset(name=name, url=url))
    return Release(version=normalize_version(tag), page=page, assets=tuple(assets))


def suffixes_for(machine: str | None = None, arch_linux: bool | None = None) -> list[str]:
    if arch_linux is None:
        arch_linux = os.path.exists("/etc/arch-release")
    if arch_linux:
        return ["PKGBUILD"]
    m = (machine or platform.machine()).lower()
    if m in ("aarch64", "arm64"):
        return ["_arm64.deb"]
    return ["_amd64.deb"]


def download_url(release: Release, suffixes: list[str] | None = None) -> str:
    for suffix in (suffixes if suffixes is not None else suffixes_for()):
        low = suffix.lower()
        for asset in release.assets:
            if asset.name.lower().endswith(low):
                return asset.url
    return release.page


def check_latest(current: str, endpoint: str = LATEST_URL, timeout: float = 15.0) -> tuple[str, Release | None]:
    """Returns ('up_to_date', rel), ('available', rel), or ('failed', None)."""
    req = urllib.request.Request(
        endpoint,
        headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": f"UsageAI-Bar/{current}",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status != 200:
                return ("failed", None)
            raw = resp.read(1 << 20)
    except (OSError, urllib.error.URLError):
        return ("failed", None)
    rel = parse(raw)
    if rel is None:
        return ("failed", None)
    if is_newer(rel.version, current):
        return ("available", rel)
    return ("up_to_date", rel)
