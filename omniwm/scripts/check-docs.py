#!/usr/bin/env python3
"""Docs-bloat policy for dotfiles/ (adapted from prune-docs template).

Tracked markdown stays thin: no plan/archive/handoff docs (git history is the
archive), a thin AGENTS.md router and total LOC budget, docs linked from the
router, and greppable traps enforced as code instead of prose.
Run from the dotfiles root: python3 omniwm/scripts/check-docs.py [--live]
"""
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent  # dotfiles/
PKG = REPO / "omniwm"
AGENTS = PKG / "AGENTS.md"
LIVE = Path.home() / ".config" / "omniwm" / "shell"

ROOT_MAX_LINES = 45
TOTAL_MD_MAX_LINES = 160
# Docs no longer allowed anywhere: git history is the record.
FORBIDDEN = re.compile(
    r"(^|/)(handoffs?|plans?|archives?)(/|\.|$)"      # folder or handoff.md
    r"|(^|/)\.claude/"                                # agent scratch space
    r"|(^|/)\d{4}-\d{2}-\d{2}"                        # dated session note
)

failures = 0


def check(name, ok, detail=""):
    global failures
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + ("" if ok else f" -- {detail}"))
    if not ok:
        failures += 1


def loc(rel):
    p = REPO / rel
    return len(p.read_text(errors="ignore").splitlines()) if p.exists() else 0


try:
    files = [f for f in subprocess.run(
        ["git", "-C", str(REPO), "ls-files"], capture_output=True,
        text=True, check=True).stdout.splitlines() if f and (REPO / f).exists()]
except (subprocess.CalledProcessError, FileNotFoundError) as exc:
    print(f"FAIL git ls-files -- {exc}")
    sys.exit(1)

md = [f for f in files if f.endswith(".md")]
pkg_md = [f for f in md if f.startswith("omniwm/")]

# 1. No tracked plan/archive/handoff docs, anywhere in the repo.
bad = [f for f in md if FORBIDDEN.search(f)]
check("no tracked plan/archive/handoff markdown", not bad, ", ".join(bad))

# 1b. No living TODO/Pending sections or dated changelog headings in omniwm docs.
stale_headings = []
for f in pkg_md:
    text = (REPO / f).read_text(errors="ignore")
    if re.search(r"^#{1,6}\s+(Pending|TODO|Changelog)\b", text, re.M | re.I):
        stale_headings.append(f"{f} (Pending/TODO)")
    if re.search(r"^#{1,6}\s+.*\(\d{4}-\d{2}-\d{2}\)", text, re.M):
        stale_headings.append(f"{f} (dated heading)")
check("no Pending/TODO or dated changelog headings in omniwm docs",
      not stale_headings, ", ".join(stale_headings))

# 1c. No dangling shell/lib/*.luau references in omniwm docs.
dangling_lib = []
for f in pkg_md:
    text = (REPO / f).read_text(errors="ignore")
    for ref in re.findall(r"`(?:shell/)?(lib/[\w.-]+\.luau)`", text):
        if not (PKG / ".config" / "omniwm" / "shell" / ref).exists():
            dangling_lib.append(f"{f}: {ref}")
check("no dangling lib/*.luau refs in omniwm docs",
      not dangling_lib, ", ".join(dangling_lib))

# 2. Thin router.
check("AGENTS.md exists (thin router)", AGENTS.exists(), "create omniwm/AGENTS.md")
check(f"AGENTS.md <= {ROOT_MAX_LINES} lines", loc("omniwm/AGENTS.md") <= ROOT_MAX_LINES,
      f"{loc('omniwm/AGENTS.md')} lines")
root_text = AGENTS.read_text(errors="ignore") if AGENTS.exists() else ""
check("AGENTS.md does not instruct living plan/handoff files",
      not re.search(r"handoff|living plan|plan file", root_text, re.I),
      "use git log as the record; never tracked plan folders")

# 3. Total package documentation budget.
total = sum(loc(f) for f in pkg_md)
check(f"tracked markdown under omniwm/ <= {TOTAL_MD_MAX_LINES} LOC",
      total <= TOTAL_MD_MAX_LINES, f"{total} LOC across {len(pkg_md)} files")

# 4. Every omniwm doc is reachable from the router; every router path exists.
orphans = [f for f in pkg_md
           if f != "omniwm/AGENTS.md" and Path(f).name not in root_text]
check("every omniwm doc is linked from AGENTS.md", not orphans, ", ".join(orphans))
linked = re.findall(r"`([\w./-]+\.md)`", root_text)
dangling = [rel for rel in linked
            if not any(f.endswith(rel) for f in files) and not (REPO / rel).exists()]
check("AGENTS.md links resolve", not dangling, ", ".join(dangling))

# 5. Greppable traps, enforced instead of documented as prose.
luau = [f for f in files if f.endswith(".luau") and f.startswith("omniwm/")]
removed_api = [f for f in luau
               if re.search(r"omniwm\.(l10n|i18n)\b",
                            (REPO / f).read_text(errors="ignore"))]
check("no use of removed omniwm.l10n API", not removed_api, ", ".join(removed_api))

settings = [f for f in files
            if f.endswith("settings.luau") and f.startswith("omniwm/")]
reserved = [f for f in settings
            if re.search(r"^\s*enabled\s*=", (REPO / f).read_text(errors="ignore"),
                         re.M)]
check("widget options use `active`, not reserved `enabled`", not reserved,
      ", ".join(reserved))

pairs_host = [f for f in luau
              if re.search(r"\bpairs\s*\(\s*ctx\.", (REPO / f).read_text(errors="ignore"))]
check("no pairs() on host ctx tables", not pairs_host, ", ".join(pairs_host))

# `omniwm.run("shell set ...")` does not publish ctx.data.vars; only the host
# command (omniwmctl shell set) does.
indirect_set = [f for f in luau
                if re.search(r'omniwm\.run\(\s*["\']shell\s+set\b',
                             (REPO / f).read_text(errors="ignore"))]
check("no omniwm.run('shell set ...') for published vars", not indirect_set,
      ", ".join(indirect_set))

# Component-context omniwm.run() accepts host commands only. Shell strings
# with redirects/metacharacters fail silently there.
component_shell = []
for f in luau:
    if not Path(f).name.startswith("component"):
        continue
    text = (REPO / f).read_text(errors="ignore")
    for match in re.finditer(r'omniwm\.run\(\s*["\']([^"\']*)["\']', text):
        if re.search(r"[;&|<>$`]", match.group(1)):
            component_shell.append(f)
            break
check("component omniwm.run avoids shell metacharacters", not component_shell,
      ", ".join(component_shell))

# Spectrum specs need explicit taper = 1 (else leading placement draws nothing).
no_taper = []
for f in luau:
    text = (REPO / f).read_text(errors="ignore")
    for m in re.finditer(r"spectrum\s*=\s*\{", text):
        if not re.search(r"taper\s*=\s*1\b", text[m.start():m.start() + 500]):
            no_taper.append(f)
            break
check("spectrum specs set taper = 1", not no_taper, ", ".join(no_taper))

# Top-bar profiles placing audio-visualizer in leading/trailing need
# workspaceBar.fullWidth = false (fullWidth draws zero spectrum bars there).
shell_luau = PKG / ".config" / "omniwm" / "shell" / "shell.luau"
fw_bad = []
center_av = []
if shell_luau.exists():
    stext = shell_luau.read_text(errors="ignore")
    heads = list(re.finditer(
        r'^        (?:\["([^"]+)"\]|(\w+)) = \{', stext, re.M))
    for i, h in enumerate(heads):
        block = stext[h.start():heads[i + 1].start() if i + 1 < len(heads) else len(stext)]
        placements = block.split("widgets = {", 1)[0]
        for sec in re.finditer(r"(leading|trailing)\s*=\s*\{([^}]*)\}", placements):
            if '"audio-visualizer"' in sec.group(2) and \
                    re.search(r"fullWidth\s*=\s*true\b", block):
                fw_bad.append(h.group(1) or h.group(2))
        if not re.search(r'position\s*=\s*"bottom"', block):
            for sec in re.finditer(r"center\s*=\s*\{([^}]*)\}", placements):
                if '"audio-visualizer"' in sec.group(1):
                    center_av.append(h.group(1) or h.group(2))
check("leading/trailing audio-visualizer profiles keep fullWidth = false",
      not fw_bad, ", ".join(fw_bad))
check("top-bar audio-visualizer avoids clipped center placement", not center_av,
      ", ".join(center_av))

# 6. Opt-in drift check: every tracked non-Markdown shell file vs the live copy.
if "--live" in sys.argv:
    drift = []
    prefix = "omniwm/.config/omniwm/shell/"
    for f in files:
        if not f.startswith(prefix) or f.endswith(".md"):
            continue
        live = LIVE / f[len(prefix):]
        if not live.exists() or live.read_bytes() != (REPO / f).read_bytes():
            drift.append(f[len(prefix):])
    check("live shell matches repo copies (--live)", not drift,
          "reconcile repo/live: " + ", ".join(drift))

print(f"\n{failures} docs-policy failure(s)" if failures
      else f"\nall docs policies satisfied ({len(pkg_md)} md files, {total} LOC)")
sys.exit(1 if failures else 0)
