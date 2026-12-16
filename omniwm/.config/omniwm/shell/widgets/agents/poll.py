#!/usr/bin/env python3
"""Agent-harness tracker for the omniwm `agents` bar widget.

Modelled on Omarchy's agents bar widget (shell/plugins/agents/):
one collector per harness writes one JSON record per agent; the panel
is a strictly passive display over those records — "a record that
appears is an agent, whoever wrote it", so adding a harness means
registering a collector below, never touching the Luau widget.

Records: ~/.local/state/omniwm/agents/usage/<id>.json (atomic replace),
fields {id, label, updatedAt, installed, status,
        processes:{tui,daemon}, usage, limits} where usage is
{tokensToday, promptsToday, sessionsToday, costToday} counted from
each harness's own local ledger (no network):
  opencode  session_message rows in opencode.db (SQL aggregation;
            fork-copied pre-boundary rows excluded)
  claude    ~/.claude/projects/**/*.jsonl assistant usage + user
            prompts, replies deduped by (requestId, message id)
  codex     ~/.codex/sessions/**/rollout-*.jsonl token_usage_record
            lines (deduped by response_id) + user_message prompts;
            latest token_count rate_limits become `limits`
  freepi    ~/.free-pi/agent/sessions/**/*.jsonl message usage +
            user prompts, replies deduped by (responseId, message id)
cursor/gemini/aider/grok/qwen/copilot/vibe/pi have no verified
local ledger here (Cursor's meters live behind its dashboard RPC),
so their usage stays null; they are tracked by process + install
presence. agy's usage counts also stay null, but its subscription
limits come from the agy CLI's /usage JSON (see usage_agy). Detection is also generic: any unregistered dir under ~/
(dot or not) holding >=2 of {sessions, skills, projects} becomes a
dynamic collector (binary = dirname), so a new harness home shows
up without code changes.
Tokens = input+output+reasoning (+cache writes where the ledger
separates them; cache reads are reused input, not new tokens).

Luau cannot read files, so records are ALSO published as one compact
shell var the widget reads via ctx.data.vars:
  omniwmctl shell set agents_state
    "v1|ts=<epoch>|skills=<n>|<id>=<tui>,<installed>,<daemon>,<tokToday>,<promptsToday>,<limitPct>|..."
(limitPct -1 = no live limit window; older 3/5-field values parse too.)
Published only on semantic change (ts excluded — the same trick as
Omarchy's updatedAt-insensitive record compare), 30s heartbeat for
the widget's stale check. Process scans run every --interval (5s);
the heavier usage collectors at most every 300s (Omarchy: 900s).

Process matching is on argv[0]'s basename (opencode-pty helpers never
match); `opencode serve` counts as a daemon, not a TUI.

Usage:
  poll.py --once [--no-publish] [--fixture FILE] [--state-dir DIR]
  poll.py --loop [--interval 5] [--state-dir DIR]
Exit codes: 0 ok, 2 usage/env error (e.g. omniwmctl missing on publish).
"""
import argparse
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone

VAR = "agents_state"
DEFAULT_STATE_DIR = os.path.expanduser("~/.local/state/omniwm/agents/usage")
USAGE_INTERVAL = 300


def local_midnight_ts():
    now = datetime.now().astimezone()
    return datetime.combine(now.date(), datetime.min.time(),
                            tzinfo=now.tzinfo).timestamp()


def parse_ts(value):
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        return dt if dt.tzinfo else dt.astimezone()
    except (ValueError, AttributeError):
        return None


def recent_jsonl(root, since_ts):
    if not os.path.isdir(root):
        return []
    found = []
    for dirpath, _dirs, files in os.walk(root):
        for name in files:
            if not name.endswith(".jsonl"):
                continue
            path = os.path.join(dirpath, name)
            try:
                if os.path.getmtime(path) >= since_ts:
                    found.append(path)
            except OSError:
                continue
    return found


def iter_lines(paths):
    for path in paths:
        try:
            with open(path, errors="ignore") as fh:
                for line in fh:
                    try:
                        yield json.loads(line)
                    except (ValueError, TypeError):
                        continue
        except OSError:
            continue


def usage_opencode(_home):
    db = os.environ.get("OPENCODE_DB") or os.path.join(
        os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share")),
        "opencode", "opencode.db")
    if not os.path.isfile(db):
        return None
    start_ms = int(local_midnight_ts() * 1000)
    query = """
        SELECT
          COALESCE(SUM(json_extract(sm.data,'$.tokens.input')
                     + json_extract(sm.data,'$.tokens.output')
                     + json_extract(sm.data,'$.tokens.reasoning')),0),
          COALESCE(SUM(json_extract(sm.data,'$.cost')),0)
        FROM session_message sm
        LEFT JOIN session_v2 sv ON sv.id = sm.session_id
        WHERE sm.type='assistant' AND sm.time_created>=?
          AND (sv.fork_boundary IS NULL OR sm.time_created>=sv.fork_boundary)
    """
    prompts_q = """
        SELECT count(*) FROM session_message sm
        LEFT JOIN session_v2 sv ON sv.id = sm.session_id
        WHERE sm.type='user' AND sm.time_created>=?
          AND (sv.fork_boundary IS NULL OR sm.time_created>=sv.fork_boundary)
    """
    sessions_q = """
        SELECT count(DISTINCT sm.session_id) FROM session_message sm
        LEFT JOIN session_v2 sv ON sv.id = sm.session_id
        WHERE sm.time_created>=?
          AND (sv.fork_boundary IS NULL OR sm.time_created>=sv.fork_boundary)
    """
    try:
        con = sqlite3.connect("file:%s?mode=ro" % db, uri=True)
        try:
            tokens, cost = con.execute(query, (start_ms,)).fetchone()
            prompts = con.execute(prompts_q, (start_ms,)).fetchone()[0]
            sessions = con.execute(sessions_q, (start_ms,)).fetchone()[0]
        finally:
            con.close()
    except sqlite3.Error:
        return None
    return {"tokensToday": int(tokens), "promptsToday": int(prompts),
            "sessionsToday": int(sessions), "costToday": round(float(cost), 4)}


def usage_claude(home):
    paths = recent_jsonl(os.path.join(home, "projects"),
                         local_midnight_ts() - 86400)
    if not paths:
        return None
    start = local_midnight_ts()
    tokens, prompts, sessions = 0, 0, set()
    seen_replies, seen_prompts = set(), set()
    for d in iter_lines(paths):
        dt = parse_ts(d.get("timestamp", ""))
        if not dt or dt.timestamp() < start:
            continue
        if d.get("sessionId"):
            sessions.add(d["sessionId"])
        msg = d.get("message") or {}
        usage = msg.get("usage") or {}
        if d.get("type") == "assistant" and usage:
            key = (d.get("requestId"), msg.get("id"))
            if key[0] is None and key[1] is None:
                key = ("uuid", d.get("uuid"))
            if key in seen_replies:
                continue
            seen_replies.add(key)
            tokens += (int(usage.get("input_tokens", 0))
                       + int(usage.get("output_tokens", 0))
                       + int(usage.get("cache_creation_input_tokens", 0)))
        elif d.get("type") == "user" and not d.get("isMeta") \
                and msg.get("role", "user") == "user":
            content = msg.get("content")
            is_prompt = bool(content.strip()) if isinstance(content, str) else \
                isinstance(content, list) and any(
                    isinstance(b, dict) and b.get("type") == "text"
                    and str(b.get("text", "")).strip() for b in content)
            if is_prompt and d.get("uuid") not in seen_prompts:
                seen_prompts.add(d.get("uuid"))
                prompts += 1
    return {"tokensToday": tokens, "promptsToday": prompts,
            "sessionsToday": len(sessions), "costToday": None}


def usage_codex(home):
    root = os.path.join(home, "sessions")
    paths = recent_jsonl(root, local_midnight_ts() - 86400)
    # Limits live in the newest token_count event even when nothing ran
    # today: also scan the 5 newest rollout files regardless of age
    # (timestamps still gate today's usage counts below).
    try:
        all_rollouts = sorted(
            (os.path.join(dp, f) for dp, _d, fs in os.walk(root) for f in fs
             if f.endswith(".jsonl")),
            key=lambda p: os.path.getmtime(p), reverse=True)[:5]
    except OSError:
        all_rollouts = []
    paths = list(dict.fromkeys(paths + all_rollouts))
    if not paths:
        return None
    start = local_midnight_ts()
    tokens, prompts, sessions = 0, 0, set()
    seen_responses = set()
    limits, limits_ts = None, 0.0
    for d in iter_lines(paths):
        dt = parse_ts(d.get("timestamp", ""))
        if not dt:
            continue
        payload = d.get("payload") or {}
        stamp = dt.timestamp()
        if d.get("type") == "event_msg" and payload.get("type") == "token_count":
            rate = payload.get("rate_limits")
            if rate and stamp >= limits_ts:
                limits_ts = stamp
                limits = {"source": "transcripts",
                          "fetchedAt": dt.astimezone().isoformat(),
                          "plan": rate.get("plan_type"),
                          "primary": rate.get("primary"),
                          "secondary": rate.get("secondary")}
            continue
        if stamp < start:
            continue
        if d.get("type") == "token_usage_record":
            rid = payload.get("response_id")
            if rid and rid not in seen_responses:
                seen_responses.add(rid)
                tokens += int((payload.get("usage") or {}).get("total_tokens", 0))
                if payload.get("session_id"):
                    sessions.add(payload["session_id"])
        elif d.get("type") == "event_msg" and payload.get("type") == "user_message":
            prompts += 1
            if payload.get("session_id"):
                sessions.add(payload["session_id"])
    usage = {"tokensToday": tokens, "promptsToday": prompts,
             "sessionsToday": len(sessions), "costToday": None}
    if limits:
        usage["limits"] = limits
    return usage


def usage_freepi(home):
    root = os.path.join(home, "agent", "sessions")
    paths = recent_jsonl(root, local_midnight_ts() - 86400)
    if not paths:
        return None
    start = local_midnight_ts()
    tokens, prompts, cost = 0, 0, 0.0
    sessions = set()
    seen_replies, seen_prompts = set(), set()
    for path in paths:
        sid, active = None, False
        for d in iter_lines([path]):
            if d.get("type") == "session" and d.get("id"):
                sid = d["id"]
            dt = parse_ts(d.get("timestamp", ""))
            if not dt or dt.timestamp() < start:
                continue
            active = True
            if d.get("type") != "message":
                continue
            msg = d.get("message") or {}
            role = msg.get("role")
            if role == "assistant":
                usage = msg.get("usage") or {}
                key = (msg.get("responseId") or d.get("responseId"),
                       msg.get("id") or d.get("id"))
                if key == (None, None):
                    key = ("row", id(d))
                if key in seen_replies:
                    continue
                seen_replies.add(key)
                tokens += (int(usage.get("input", 0))
                           + int(usage.get("output", 0))
                           + int(usage.get("reasoning", 0))
                           + int(usage.get("cacheWrite", 0)))
                c = usage.get("cost")
                if isinstance(c, dict):
                    cost += float(c.get("total") or 0)
            elif role == "user":
                content = msg.get("content")
                is_prompt = bool(content.strip()) if isinstance(content, str) else \
                    isinstance(content, list) and any(
                        isinstance(b, dict) and b.get("type") == "text"
                        and str(b.get("text", "")).strip() for b in content)
                key = d.get("id") or msg.get("timestamp")
                if is_prompt and key not in seen_prompts:
                    seen_prompts.add(key)
                    prompts += 1
        if active and sid:
            sessions.add(sid)
    return {"tokensToday": tokens, "promptsToday": prompts,
            "sessionsToday": len(sessions),
            "costToday": round(cost, 4) if cost else None}


def usage_agy(_home):
    """Limits from the agy CLI's own /usage JSON (Omarchy's agy source):
    command.data.groups[].buckets[] carry remaining_fraction + reset_time
    per window. The record keeps every bucket; the published primary is
    the most-consumed bucket (the var carries one percent per harness)."""
    binary = shutil.which("agy")
    if not binary:
        return None
    try:
        out = subprocess.run([binary, "-p", "/usage", "--output-format", "json"],
                             capture_output=True, text=True, timeout=20)
        text = out.stdout[out.stdout.index("{"):]
        parsed = json.loads(text)
    except (ValueError, subprocess.SubprocessError, OSError):
        return None
    groups = ((parsed.get("command") or {}).get("data") or {}).get("groups") or []
    windows = {"hourly": 60, "daily": 1440, "weekly": 10080, "monthly": 43200}
    buckets = []
    for group in groups:
        for bucket in group.get("buckets") or []:
            remaining = bucket.get("remaining_fraction")
            if remaining is None:
                continue
            reset = parse_ts(bucket.get("reset_time") or "")
            buckets.append({
                "id": bucket.get("id"), "name": bucket.get("name"),
                "group": group.get("name"), "window": bucket.get("window"),
                "used_percent": round((1 - float(remaining)) * 100, 1),
                "window_minutes": windows.get(bucket.get("window") or ""),
                "resets_at": int(reset.timestamp()) if reset else None,
            })
    if not buckets:
        return None
    primary = max(buckets, key=lambda b: b["used_percent"])
    secondary = next((b for b in buckets if b is not primary), None)
    return {"tokensToday": 0, "promptsToday": 0, "sessionsToday": 0,
            "costToday": None,
            "limits": {"source": "agy-cli",
                       "fetchedAt": datetime.now(timezone.utc).isoformat(),
                       "plan": None, "primary": primary,
                       "secondary": secondary, "buckets": buckets}}


class Collector:
    """One harness. `usage_collector(home)` returns a usage dict (see
    module docstring) or None; a "limits" key inside it is lifted into
    the record's limits field."""

    def __init__(self, cid, label, binary, home_rel, usage_collector=None,
                 aliases=()):
        self.id, self.label = cid, label
        self.binary, self.home_rel = binary, home_rel
        self.usage_collector = usage_collector
        # Extra argv0 basenames that are really this harness (e.g. the
        # `agy` shim execs the `antigravity` binary).
        self.aliases = aliases

    @property
    def home(self):
        return os.path.join(os.path.expanduser("~"), self.home_rel)

    def installed(self):
        if shutil.which(self.binary):
            return True
        try:
            return os.path.isdir(self.home) and bool(os.listdir(self.home))
        except OSError:
            return False

    def usage(self):
        if not self.usage_collector:
            return None, None
        try:
            result = self.usage_collector(self.home)
        except Exception:
            return None, None
        if not result:
            return None, None
        return result, result.pop("limits", None)


COLLECTORS = [
    Collector("opencode", "OpenCode", "opencode", ".config/opencode",
              usage_opencode),
    Collector("claude", "Claude", "claude", ".claude", usage_claude),
    Collector("codex", "Codex", "codex", ".codex", usage_codex),
    Collector("grok", "Grok", "grok", ".grok"),
    Collector("agy", "Antigravity", "agy", ".gemini", usage_agy,
              aliases=("antigravity",)),
    Collector("cursor", "Cursor", "cursor", ".cursor"),
    Collector("gemini", "Gemini", "gemini", ".gemini"),
    Collector("qwen", "Qwen Code", "qwen", ".qwen"),
    Collector("copilot", "Copilot", "copilot", ".copilot"),
    Collector("vibe", "Mistral Vibe", "vibe", ".vibe"),
    Collector("pi", "Pi", "pi", ".pi"),
    Collector("freepi", "Freepi", "free-pi-cli", ".free-pi", usage_freepi,
              aliases=("free-pi",)),
    Collector("aider", "Aider", "aider", ".aider"),
]
BY_BINARY = {c.binary: c for c in COLLECTORS}
BY_ID = {c.id: c for c in COLLECTORS}

# Generic ~/ discovery: a top-level dir in $HOME (dot or not) counts as
# an unregistered harness home when it holds >=2 agent-artifact markers.
# System/tooling dirs are denylisted outright; the >=2 rule keeps
# one-marker dirs (e.g. LM Studio's projects/) out.
DISCOVERY_MARKERS = {"sessions", "skills", "projects"}
DISCOVERY_DENYLIST = {
    ".cache", ".config", ".local", ".ssh", ".gnupg", ".docker", ".cargo",
    ".rustup", ".npm", ".nvm", ".bun", ".homebrew", ".matplotlib", ".vim",
    ".newsboat", ".kittybrowser", ".zsh_sessions", ".Trash", ".fm",
    ".foni", ".fx", ".lazyssh", ".look", ".t3", ".lmstudio", ".CFUserTextEncoding",
    "Library", "Applications", "Documents", "Downloads", "Pictures",
    "Music", "Movies", "Public", "bin", "dotfiles",
}
_discovery_cache = None


def discover_collectors(home=None):
    """Unregistered harness homes under ~/, as dynamic Collectors."""
    global _discovery_cache
    if home is None and _discovery_cache is not None:
        return _discovery_cache
    home = home or os.path.expanduser("~")
    known_ids = {c.id for c in COLLECTORS}
    known_homes = {os.path.basename(c.home_rel.rstrip("/")) for c in COLLECTORS}
    found = []
    try:
        entries = os.listdir(home)
    except OSError:
        entries = []
    for name in entries:
        path = os.path.join(home, name)
        if not os.path.isdir(path) or name in DISCOVERY_DENYLIST:
            continue
        cid = name.lstrip(".").lower()
        if not cid or cid in known_ids \
                or name.lstrip(".") in known_homes \
                or not all(ch.isalnum() or ch == "-" for ch in cid):
            continue
        try:
            children = set(os.listdir(path))
        except OSError:
            continue
        if len(children & DISCOVERY_MARKERS) < 2:
            continue
        found.append(Collector(cid, cid.capitalize(), cid, name))
    if home == os.path.expanduser("~"):
        _discovery_cache = found
    return found


def active_collectors():
    """Registered collectors plus generically discovered ~/ harnesses."""
    return COLLECTORS + discover_collectors()


def classify(ps_text, collectors=None):
    """Return {id: (tui_count, daemon_count)} from `ps -o ... command` text."""
    collectors = COLLECTORS if collectors is None else collectors
    by_binary = {}
    for c in collectors:
        by_binary[c.binary] = c
        for alias in c.aliases:
            by_binary[alias] = c
    counts = {c.id: [0, 0] for c in collectors}
    for line in ps_text.splitlines():
        parts = line.split(None, 5)
        if len(parts) < 6:
            continue
        argv = parts[5].split()
        if not argv:
            continue
        collector = by_binary.get(os.path.basename(argv[0]))
        if not collector:
            continue
        # Daemon subcommands (opencode serve, codex app-server) are
        # background processes, not interactive TUIs — TUIs the user
        # "stopped" often leave these behind with ppid 1.
        daemon_sub = {"opencode": "serve", "codex": "app-server"}.get(collector.id)
        if daemon_sub and len(argv) > 1 and argv[1] == daemon_sub:
            counts[collector.id][1] += 1
        else:
            counts[collector.id][0] += 1
    return {cid: (tui, daemon) for cid, (tui, daemon) in counts.items()}


def collect(collector, counts, usage_entry=None, now=None):
    tui, daemon = counts.get(collector.id, (0, 0))
    usage, limits = usage_entry if usage_entry is not None else (None, None)
    status = ("running" if tui else "daemon" if daemon
              else "installed" if collector.installed() else "missing")
    return {
        "id": collector.id,
        "label": collector.label,
        "updatedAt": (now or datetime.now(timezone.utc)).isoformat(),
        "installed": collector.installed(),
        "status": status,
        "processes": {"tui": tui, "daemon": daemon},
        "usage": usage,
        "limits": limits,
    }


def collect_all(ps_text, usage_map=None, now=None, disabled=frozenset()):
    collectors = [c for c in active_collectors() if c.id not in disabled]
    counts = classify(ps_text, collectors)
    usage_map = usage_map or {}
    return [collect(c, counts, usage_map.get(c.id), now) for c in collectors]


_last_good_usage = {}


def refresh_usage(disabled=frozenset()):
    """Collect usage per harness. A failed/empty check keeps the last
    good entry (Omarchy's rule) so a transient collector failure —
    e.g. `agy -p /usage` racing a TUI launch — doesn't blank the bar
    until the next 300s refresh."""
    result = {}
    for c in active_collectors():
        if c.id in disabled:
            continue
        entry = c.usage()
        if entry == (None, None) and c.id in _last_good_usage:
            entry = _last_good_usage[c.id]
        elif entry != (None, None):
            _last_good_usage[c.id] = entry
        result[c.id] = entry
    return result


def skill_count(agents_dir):
    skills = os.path.join(agents_dir, "skills")
    try:
        return sum(1 for e in os.listdir(skills)
                   if os.path.isdir(os.path.join(skills, e)))
    except OSError:
        return 0


def write_records(records, state_dir):
    """Write one JSON record per agent, atomically (tmp + os.replace)."""
    os.makedirs(state_dir, exist_ok=True)
    for record in records:
        path = os.path.join(state_dir, record["id"] + ".json")
        tmp = path + ".tmp"
        with open(tmp, "w") as fh:
            json.dump(record, fh, indent=1, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)


def limit_pct(record, now_ts=None):
    """Primary limit window's used percent, or -1 if none live."""
    limits = record.get("limits") or {}
    primary = limits.get("primary") or {}
    resets = primary.get("resets_at")
    if primary.get("used_percent") is None:
        return -1
    if resets is not None and resets <= (now_ts or time.time()):
        return -1  # window already reset; stale percent is meaningless
    return int(round(float(primary["used_percent"])))


def build_state(records, skills, ts=None):
    fields = []
    for r in records:
        usage = r.get("usage") or {}
        fields.append("%s=%d,%d,%d,%d,%d,%d" % (
            r["id"], r["processes"]["tui"], 1 if r["installed"] else 0,
            r["processes"]["daemon"],
            int(usage.get("tokensToday") or 0),
            int(usage.get("promptsToday") or 0),
            limit_pct(r, ts)))
    return "v1|ts=%d|skills=%d|%s" % (int(ts or time.time()), skills,
                                     "|".join(fields))


def semantic(state):
    """State minus the ts field, for change detection."""
    return "|".join(p for p in state.split("|") if not p.startswith("ts="))


def get_ps(fixture=None):
    if fixture:
        with open(fixture) as fh:
            return fh.read()
    out = subprocess.run(
        ["ps", "-o", "pid,ppid,tty,etime,pcpu,command", "-u",
         os.environ.get("USER", "")],
        capture_output=True, text=True, check=True)
    return out.stdout


def publish(state):
    ctl = shutil.which("omniwmctl")
    if not ctl:
        print("omniwmctl not on PATH; cannot publish", file=sys.stderr)
        return False
    result = subprocess.run([ctl, "shell", "set", VAR, state],
                            capture_output=True, text=True)
    return result.returncode == 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--once", action="store_true")
    mode.add_argument("--loop", action="store_true")
    ap.add_argument("--interval", type=float, default=5.0)
    ap.add_argument("--fixture", help="read ps output from FILE instead of ps")
    ap.add_argument("--no-publish", action="store_true")
    ap.add_argument("--agents-dir", default=os.path.expanduser("~/.agents"))
    ap.add_argument("--state-dir", default=DEFAULT_STATE_DIR)
    ap.add_argument("--disable", default="",
                    help="comma-separated harness ids to not collect "
                         "(widget-side equivalent: track<Id> settings)")
    args = ap.parse_args(argv)
    disabled = frozenset(x.strip() for x in args.disable.split(",") if x.strip())

    usage_cache, usage_at = {}, 0.0

    def snapshot(force_usage=False):
        nonlocal usage_cache, usage_at
        if force_usage or time.time() - usage_at >= USAGE_INTERVAL:
            usage_cache, usage_at = refresh_usage(disabled), time.time()
        records = collect_all(get_ps(args.fixture), usage_cache,
                              disabled=disabled)
        write_records(records, args.state_dir)
        return build_state(records, skill_count(args.agents_dir))

    if args.once:
        state = snapshot(force_usage=True)
        print(state)
        if not args.no_publish:
            return 0 if publish(state) else 2
        return 0

    last_semantic, last_pub = None, 0.0
    while True:
        state = snapshot()
        now = time.time()
        if semantic(state) != last_semantic or now - last_pub >= 30:
            if publish(state):
                last_semantic, last_pub = semantic(state), now
            else:
                last_pub = now  # avoid hammering a missing omniwmctl
        time.sleep(max(0.5, args.interval))


if __name__ == "__main__":
    sys.exit(main())
