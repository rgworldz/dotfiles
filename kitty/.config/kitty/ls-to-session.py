#!/usr/bin/env python3
"""Convert `kitty @ ls` JSON on stdin into a kitty session file on stdout.

Exits nonzero when there is nothing to restore, so callers never overwrite
a good snapshot with an empty one.
"""
import json
import sys


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 1
    lines = []
    first_os_window = True
    for ow in data:
        tabs = ow.get("tabs") or []
        if not tabs:
            continue
        if not first_os_window:
            lines.append("new_os_window")
        first_os_window = False
        for tab in tabs:
            # Never persist tab titles: `new_tab <title>` plants a sticky
            # user_title in kitty that shadows the live shell-integration
            # title after a session restore. Restored tabs must inherit
            # their title from whatever is actually running.
            lines.append("new_tab")
            layout = tab.get("layout")
            if layout:
                lines.append(f"layout {layout}")
            for w in tab.get("windows") or []:
                cwd = w.get("cwd") or ""
                prefix = f"--cwd={cwd} " if cwd else ""
                lines.append(f"launch {prefix}fish")
    if not lines:
        return 1
    sys.stdout.write("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
