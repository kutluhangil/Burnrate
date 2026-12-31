#!/usr/bin/env python3
"""Collects the licences of the Go modules that end up in the shipped programs.

  scripts/licenses.py          writes licenses/core.txt and licenses/windows.txt
  scripts/licenses.py --check  fails when a file is out of date (after a dependency change)

Their licences (BSD, MIT) ask that the text comes with every binary copy, so each app ships its file.
"""
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROGRAMS = {
    "core.txt": [("core", ["./cmd/burnrate-core", "./cmd/burnrate-lite-core"], ["darwin", "linux", "windows"])],
    "windows.txt": [("core", ["./cmd/burnrate-core"], ["windows"]), ("windows", ["."], ["windows"])],
}
RULE = "=" * 78


def go(folder, *args, system="darwin"):
    env = {**os.environ, "GOOS": system, "GOARCH": "amd64", "CGO_ENABLED": "0"}
    return subprocess.run(["go", *args], cwd=ROOT / folder, env=env, check=True, capture_output=True, text=True).stdout


def modules(programs):
    """Path to (version, folder) of every module linked into the programs."""
    found = {}
    for folder, packages, systems in programs:
        for system in systems:
            template = "{{with .Module}}{{if .Version}}{{.Path}}\t{{.Version}}\t{{.Dir}}{{end}}{{end}}"
            for line in go(folder, "list", "-deps", "-f", template, *packages, system=system).splitlines():
                if line:
                    path, version, place = line.split("\t")
                    found[path] = (version, Path(place))
    return found


def collect(programs):
    root = Path(json.loads(go("core", "env", "-json", "GOROOT"))["GOROOT"])
    parts = ["Burnrate is built with the open source software below. Thank you to its authors.\n"]
    listed = [("The Go standard library", [root / "LICENSE"])]
    for path, (version, place) in sorted(modules(programs).items()):
        files = sorted(p for p in place.iterdir()
                       if p.name.upper().startswith(("LICENSE", "LICENCE", "COPYING", "NOTICE")) and "LOGO" not in p.name)
        if not files:
            sys.exit(f"error: {path} {version} has no licence file")
        listed.append((f"{path} {version}", files))
    for name, files in listed:
        texts = [p.read_text(encoding="utf-8").replace("\r\n", "\n").strip() for p in files]
        parts.append(f"{RULE}\n{name}\n{RULE}\n\n" + "\n\n".join(texts) + "\n")
    return "\n".join(parts)


def main():
    stale = []
    for name, programs in PROGRAMS.items():
        file, text = ROOT / "licenses" / name, collect(programs)
        if "--check" not in sys.argv:
            file.write_text(text, encoding="utf-8")
        elif not file.exists() or file.read_text(encoding="utf-8") != text:
            stale.append(name)
    if stale:
        sys.exit(f"error: licenses/{', '.join(stale)} out of date: run scripts/licenses.py")


if __name__ == "__main__":
    main()
