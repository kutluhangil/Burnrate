#!/usr/bin/env python3
"""Regenerate core/internal/pricing/catalog.json from https://models.dev/api.json.

Keeps only the first-party Anthropic, OpenAI and Google models that have token prices.
Usage: scripts/update-pricing.py [path/to/api.json]   (downloads when no path is given)
"""

import json
import sys
import urllib.request
from datetime import date
from pathlib import Path

PROVIDERS = ("anthropic", "openai", "google")
FIELDS = ("input", "output", "cache_read", "cache_write")
OUT = Path(__file__).resolve().parent.parent / "core" / "internal" / "pricing" / "catalog.json"


def load(argv):
    if len(argv) > 1:
        return json.loads(Path(argv[1]).read_text())
    req = urllib.request.Request("https://models.dev/api.json", headers={"User-Agent": "usageai-bar"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def price(cost):
    return {k: cost[k] for k in FIELDS if isinstance(cost.get(k), (int, float))}


def main(argv):
    data = load(argv)
    models = {}
    for provider in PROVIDERS:
        for model_id, model in sorted(data[provider]["models"].items()):
            cost = model.get("cost") or {}
            if "input" not in cost or "output" not in cost:
                continue
            entry = {"provider": provider, **price(cost)}
            tiers = [
                {"context": t["tier"]["size"], **price(t)}
                for t in cost.get("tiers", [])
                if t.get("tier", {}).get("type") == "context"
            ]
            if tiers:
                entry["tiers"] = sorted(tiers, key=lambda t: t["context"])
            models.setdefault(model_id, entry)
    OUT.write_text(json.dumps({"source": "models.dev", "generated": date.today().isoformat(),
                               "models": models}, indent=1, sort_keys=True) + "\n")
    print(f"{OUT}: {len(models)} models")


if __name__ == "__main__":
    main(sys.argv)
