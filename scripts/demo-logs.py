#!/usr/bin/env python3
"""Writes made-up Claude Code, Codex and Gemini CLI logs for screenshots and demos.

    python3 scripts/demo-logs.py <dir>
    HOME=<dir> CLAUDE_CONFIG_DIR=<dir>/.claude CODEX_HOME=<dir>/.codex USAGEAI_DATA_DIR=<dir>/data \
      USAGEAI_CACHE_DIR=<dir>/cache "/Applications/UsageAI Bar.app/Contents/MacOS/UsageAI Bar" --show-panel

Project names, sizes and times are invented; the last 40 days end at the current hour.
"""
import json
import random
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

root = Path(sys.argv[1])
rnd = random.Random(7)
now = datetime.now(timezone.utc).replace(minute=0, second=0, microsecond=0)
projects = ["atlas-web", "ledger-api", "pixel-garden", "notes-sync"]


def ts(t):
    return t.strftime("%Y-%m-%dT%H:%M:%S.000Z")


def sessions(day_index):
    """A weekly rhythm with a few quiet days."""
    weekday = (now - timedelta(days=day_index)).weekday()
    base = 0 if weekday >= 5 and rnd.random() < 0.6 else rnd.randint(1, 3)
    return max(base, 1) if day_index == 0 else base


def claude(day, n):
    for s in range(n):
        start = day + timedelta(hours=rnd.randint(9, 20), minutes=rnd.randint(0, 50))
        if day.date() == now.date() and s == 0:
            start = now - timedelta(hours=2)
        if start > now:
            continue
        proj = rnd.choice(projects)
        sid = f"demo-{day:%m%d}-{s}"
        path = root / ".claude" / "projects" / f"-Users-demo-{proj}" / f"{sid}.jsonl"
        path.parent.mkdir(parents=True, exist_ok=True)
        t, lines = start, []
        model = "claude-opus-5-5" if rnd.random() < 0.7 else "claude-sonnet-5-5"
        for i in range(rnd.randint(20, 70)):
            t += timedelta(seconds=rnd.randint(8, 90))
            if t > now:
                break
            last = i % 9 == 8
            lines.append({"type": "assistant", "timestamp": ts(t), "sessionId": sid, "cwd": f"/Users/demo/{proj}",
                          "requestId": f"req_{sid}_{i}", "message": {
                              "id": f"msg_{sid}_{i}", "model": model, "role": "assistant",
                              "stop_reason": "end_turn" if last else "tool_use",
                              "usage": {"input_tokens": rnd.randint(5, 60), "output_tokens": rnd.randint(150, 1800),
                                        "cache_read_input_tokens": rnd.randint(30_000, 160_000),
                                        "cache_creation_input_tokens": rnd.randint(500, 9000)}}})
        path.write_text("\n".join(json.dumps(x, separators=(",", ":")) for x in lines) + "\n")


def codex(day, n):
    for s in range(n):
        start = day + timedelta(hours=rnd.randint(10, 19))
        if start > now:
            continue
        sid = f"codex-{day:%m%d}-{s}"
        path = root / ".codex" / "sessions" / f"{start:%Y/%m/%d}" / f"rollout-{start:%Y-%m-%dT%H-%M-%S}-{sid}.jsonl"
        path.parent.mkdir(parents=True, exist_ok=True)
        lines = [{"timestamp": ts(start), "type": "session_meta", "payload": {"id": sid, "cwd": f"/Users/demo/{rnd.choice(projects)}"}},
                 {"timestamp": ts(start), "type": "turn_context", "payload": {"model": "gpt-6-luna"}}]
        tot = {"input_tokens": 0, "cached_input_tokens": 0, "cache_write_input_tokens": 0, "output_tokens": 0,
               "reasoning_output_tokens": 0, "total_tokens": 0}
        t = start
        for _ in range(rnd.randint(5, 25)):
            t += timedelta(seconds=rnd.randint(10, 120))
            if t > now:
                break
            last = {"input_tokens": rnd.randint(8000, 40000), "cached_input_tokens": 0, "cache_write_input_tokens": 0,
                    "output_tokens": rnd.randint(200, 2000), "reasoning_output_tokens": rnd.randint(0, 500)}
            last["cached_input_tokens"] = int(last["input_tokens"] * 0.8)
            last["total_tokens"] = last["input_tokens"] + last["output_tokens"]
            for k in tot:
                tot[k] += last[k]
            lines.append({"timestamp": ts(t), "type": "event_msg",
                          "payload": {"type": "token_count", "info": {"total_token_usage": dict(tot), "last_token_usage": last}}})
        path.write_text("\n".join(json.dumps(x, separators=(",", ":")) for x in lines) + "\n")


def gemini(day):
    start = day + timedelta(hours=rnd.randint(11, 18))
    if start > now:
        return
    sid = f"gem-{day:%m%d}"
    path = root / ".gemini" / "tmp" / "demo" / "chats" / f"session-{start:%Y-%m-%dT%H-%M}-{sid}.jsonl"
    path.parent.mkdir(parents=True, exist_ok=True)
    lines = [{"sessionId": sid, "projectHash": "demo", "startTime": ts(start), "lastUpdated": ts(start), "kind": "main"}]
    t = start
    for i in range(rnd.randint(4, 14)):
        t += timedelta(seconds=rnd.randint(15, 100))
        inp = rnd.randint(9000, 60000)
        lines.append({"id": f"{sid}-{i}", "timestamp": ts(t), "type": "gemini", "content": [], "model": "gemini-3.1-pro-preview",
                      "tokens": {"input": inp, "output": rnd.randint(200, 1500), "cached": int(inp * 0.6),
                                 "thoughts": rnd.randint(50, 600), "tool": 0, "total": inp}})
    path.write_text("\n".join(json.dumps(x, separators=(",", ":")) for x in lines) + "\n")


for d in range(40):
    day = (now - timedelta(days=d)).replace(hour=0)
    claude(day, sessions(d))
    if rnd.random() < 0.45:
        codex(day, rnd.randint(1, 2))
    if rnd.random() < 0.3:
        gemini(day)
print("demo logs in", root)
