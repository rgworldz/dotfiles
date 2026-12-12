#!/usr/bin/env python3
"""Docs-bloat policy for omniwm/ (adapted from prune-docs template).

Tracked markdown under omniwm/ stays thin: no plan/archive/handoff folders
(git history is the archive), a thin AGENTS.md router, and a total LOC
budget. Run from anywhere: python3 omniwm/scripts/check-docs.py
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent  # omniwm/
REPO = ROOT.parent  # dotfiles/ (git root)
AGENTS = ROOT / "AGENTS.md"
ROOT_MAX_LINES = 60
TOTAL_MD_MAX_LINES = 250
WATCH = {"shell/widgets/NOTES.md": 60, "shell/widgets/audio-visualizer/README.md": 110}

failures = 0


def check(name, ok, detail=""):
    global failures
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + ("" if ok else f" -- {detail}"))
    if not ok:
        failures += 1


try:
    out = subprocess.run(
        ["git", "-C", str(REPO), "ls-files", "omniwm/"],
        capture_output=True, text=True, check=True,
    ).stdout
    files = [f[len("omniwm/"):] for f in out.splitlines() if f]
except Exception:
    files = []
    check("git ls-files works", False, "not a git repo or git missing")

md = [f for f in files if f.endswith(".md")]
forbidden = re.compile(r"(^|/)(plans?|archives?|handoffs)(\/|$)|\.claude/|^\d{4}-")
bad = [f for f in md if forbidden.search(f)]
check("no tracked plan/archive/handoff markdown", not bad, ", ".join(bad))


def loc(rel):
    p = ROOT / rel
    return len(p.read_text(errors="ignore").splitlines()) if p.exists() else 0


check("AGENTS.md exists (thin router)", AGENTS.exists(), "create omniwm/AGENTS.md")
check(f"AGENTS.md <= {ROOT_MAX_LINES} lines", loc("AGENTS.md") <= ROOT_MAX_LINES,
      f"{loc('AGENTS.md')} lines")
for rel, budget in WATCH.items():
    check(f"{rel} <= {budget} lines", loc(rel) <= budget, f"{loc(rel)} lines")
total = sum(loc(f) for f in md)
check(f"tracked markdown under omniwm/ <= {TOTAL_MD_MAX_LINES} LOC",
      total <= TOTAL_MD_MAX_LINES, f"{total} LOC across {len(md)} files")

root_text = AGENTS.read_text(errors="ignore") if AGENTS.exists() else ""
check("AGENTS.md does not instruct living plan/handoff files",
      not re.search(r"handoff|living plan|plan file", root_text, re.I),
      "use git log as the record; never tracked plan folders")

print(f"\n{failures} docs-policy failure(s)" if failures
      else f"\nall docs policies satisfied ({len(md)} md files, {total} LOC)")
sys.exit(1 if failures else 0)
