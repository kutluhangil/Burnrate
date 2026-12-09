# Quota fixtures (from QuotaDeck)

Brought over from QuotaDeck's `providers/tests/fixtures` when it merged into Burnrate (0.6.0). The
limit parsers in `core/internal/sources` and `core/internal/limits` test against them.

Files without a `synthetic_` prefix are real log lines from the author's machine, anonymised: prompt
and reply text emptied or never present, uuids, paths, repository names and request ids replaced.
Every counter, model name, limit reading and timestamp is verbatim. `synthetic_` files cover shapes
the formats allow but that machine did not produce; the `synthetic_noise` files hold record types
(including made-up prompt text) that a parser must skip.

| Folder | Source | What it covers |
|---|---|---|
| `claude/` | Burnrate's status line hook output | `statusline_reading.jsonl`: the 5 h and 7 d `rate_limits` the hook keeps (no cwd, session id, transcript path or model). `synthetic_statusline_live`: with `context_window` counters. `synthetic_statusline_partial`: `five_hour` missing, then `rate_limits` empty, as before a session's first reply |
| `codex/` | `~/.codex/sessions/**/rollout-*.jsonl` | `token_count` records with `rate_limits`: 7 d on Plus, 30 d at 100 %, monthly in the primary slot, `rate_limits: null`, `info: null`, premium with no window, both windows, resumed and re-emitted records, `session_meta` with cwd |
| `copilot/` | `~/.copilot/session-state/*/events.jsonl` | `session.shutdown` counters per model, premium requests, `quota_exceeded` (402), a `context_limit` error that says nothing about quota, `session.start` with cwd |
| `docker/` | `docker ps -a`, `docker stats --no-stream`, `docker system df` with `--format '{{json .}}'` | Portainer (no health check, no Compose), a Compose project with a healthy and an unhealthy service, an exited container, and one corrupt line per file. `core/internal/docker` tests against them |
| `antigravity/` | `~/.gemini/antigravity/log/cli-*.log`, `agy -p /usage` | `QUOTA_EXHAUSTED` with `quotaResetTimeStamp` per model; the `/usage` JSON with weekly buckets |

QuotaDeck's Antigravity `history.jsonl` fixture is not here: it holds prompt text, which Burnrate
never reads.
