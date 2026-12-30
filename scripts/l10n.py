#!/usr/bin/env python3
"""Regenerates the string catalogs from the source and the Turkish translations.

    python3 scripts/l10n.py            write every catalog
    python3 scripts/l10n.py --check    fail if a key has no translation or a catalog is stale

Keys come from L("…") calls in UsageUI and LiteUI and String(localized: "…") calls in the two apps.
Translations live in app/l10n/tr.json, one flat object for every target.
"""
import glob
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app")
TARGETS = [
    ("L(\"", os.path.join(ROOT, "Packages/UsageKit/Sources/UsageUI"), "Resources/Localizable.xcstrings"),
    ("String(localized: \"", os.path.join(ROOT, "App/Sources"), "../Resources/Localizable.xcstrings"),
    ("L(\"", os.path.join(ROOT, "Packages/UsageKit/Sources/LiteUI"), "Resources/Localizable.xcstrings"),
    ("String(localized: \"", os.path.join(ROOT, "Lite/Sources"), "../Resources/Localizable.xcstrings"),
]
# Interpolations that are integers (%lld); everything else is a string (%@).
INTEGERS = {"period.sessions", "Int(progress * 100)", "percent"}
# English singular forms for keys that count something; the key itself is the plural.
EN_SINGULAR = {"%lld sessions": "%lld session"}


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def entry(key, tr):
    loc = {"tr": unit(tr.get(key, key))}
    if key in EN_SINGULAR:
        loc["en"] = {"variations": {"plural": {"one": unit(EN_SINGULAR[key]), "other": unit(key)}}}
    return {"localizations": loc}


def calls(text, opener):
    out, i = [], 0
    while (i := text.find(opener, i)) >= 0:
        if i > 0 and (text[i - 1].isalnum() or text[i - 1] == "_"):
            i += 1
            continue
        j, buf = i + len(opener), ""
        while text[j] != '"':
            if text.startswith("\\(", j):
                k, depth = j + 2, 1
                while depth:
                    depth += {"(": 1, ")": -1}.get(text[k], 0)
                    k += 1
                buf += text[j:k]
                j = k
            elif text[j] == "\\":
                buf += text[j:j + 2]
                j += 2
            else:
                buf += text[j]
                j += 1
        out.append(buf)
        i = j
    return out


def key_of(raw):
    res, i = "", 0
    while i < len(raw):
        if raw.startswith("\\(", i):
            k, depth = i + 2, 1
            while depth:
                depth += {"(": 1, ")": -1}.get(raw[k], 0)
                k += 1
            res += "%lld" if raw[i + 2:k - 1] in INTEGERS else "%@"
            i = k
        else:
            # LocalizationValue escapes a literal % as %% in the lookup key, but only beside an interpolation.
            res += "%%" if raw[i] == "%" and "\\(" in raw else raw[i]
            i += 1
    return res.replace('\\"', '"')


def main():
    tr = json.load(open(os.path.join(ROOT, "l10n/tr.json"), encoding="utf-8"))
    check = "--check" in sys.argv
    used, missing, stale = set(), [], []
    for opener, src, rel in TARGETS:
        keys = []
        for f in sorted(glob.glob(src + "/*.swift")):
            for raw in calls(open(f, encoding="utf-8").read(), opener):
                k = key_of(raw)
                if k not in keys:
                    keys.append(k)
        used.update(keys)
        missing += [k for k in keys if k not in tr]
        catalog = {"sourceLanguage": "en", "version": "1.0", "strings": {
            k: entry(k, tr) for k in keys}}
        text = json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
        path = os.path.normpath(os.path.join(src, rel))
        current = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
        if check:
            if current != text:
                stale.append(path)
        else:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "w", encoding="utf-8").write(text)
            print(f"wrote {len(keys)} keys to {os.path.relpath(path, ROOT)}")
    unused = sorted(set(tr) - used)
    if unused:
        print("unused translations:", unused)
    if missing:
        print("MISSING:")
        for k in missing:
            print(json.dumps(k, ensure_ascii=False))
    if stale:
        print("stale catalogs (run scripts/l10n.py):", stale)
    sys.exit(1 if missing or stale else 0)


if __name__ == "__main__":
    main()
