#!/usr/bin/env python3
"""Sync fastfetch colors from Scene's theme.json.

Mirrors sync-border-theme.py: reads ~/.config/scene/theme.json, takes the
active variant (light/dark by "appearance"), and rewrites only the color
fields in ~/.config/fastfetch/config.jsonc:

  * display.color.keys   <- terminal ansi[7] (the theme's primary text color)
  * each module keyColor <- the role for that row (see ROLE_MAP)

All values stay uncolored, so they render in the terminal's foreground —
which Scene already sets from the theme. The config is parsed
and re-emitted as JSON; key order is preserved, but formatting/comments are
normalized. Runs from launchd whenever Scene rewrites theme.json.
"""

from __future__ import annotations

import json
import os
import re
from pathlib import Path

THEME_PATH = Path(os.environ.get("SCENE_THEME_JSON", Path.home() / ".config/scene/theme.json")).expanduser()
CONFIG_PATH = Path(
    os.environ.get("FASTFETCH_CONFIG", Path.home() / ".config/fastfetch/config.jsonc")
).expanduser()

# Row key -> Scene role. Interface roles take precedence; ANSI fallbacks keep
# the config sensible for themes missing an interface field.
ROLE_MAP = {
    "os": ("accent", 4),
    "uptime": ("purple", 5),
    "shell": ("warning", 3),
    "prompt": ("success", 2),
    "term": ("info", 4),
    "font": ("accent", 4),
    "wm": ("cyan", 6),
}


def normalize_hex(value: object) -> str | None:
    if not isinstance(value, str):
        return None
    value = value.strip()
    if not re.fullmatch(r"#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})", value):
        return None
    if len(value) == 4:  # expand #abc
        return "#" + "".join(c * 2 for c in value[1:]).lower()
    return value.lower()


def active_variant(data: dict) -> dict | None:
    variants = data.get("variants")
    if not isinstance(variants, dict) or not variants:
        return None
    appearance = str(data.get("appearance") or "dark").lower()
    variant = variants.get(appearance)
    return variant if isinstance(variant, dict) else next(
        (v for v in variants.values() if isinstance(v, dict)), None
    )


def load_colors() -> dict[str, str] | None:
    try:
        data = json.loads(THEME_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None  # Scene rewrites this file; ignore a transient partial read.
    variant = active_variant(data)
    if not isinstance(variant, dict):
        return None

    interface = variant.get("interface") or {}
    terminal = variant.get("terminal") or {}
    ansi = [
        normalize_hex(item)
        for item in (terminal.get("ansi") or [])
        if normalize_hex(item)
    ]

    def role(name: str, ansi_index: int) -> str | None:
        return normalize_hex(interface.get(name)) or (
            ansi[ansi_index] if ansi_index < len(ansi) else None
        )

    foreground = normalize_hex(interface.get("foreground")) or (
        ansi[7] if len(ansi) > 7 else None
    )
    if not foreground:
        return None

    colors = {"keys": foreground, "output": foreground, "foreground": foreground}
    for key, (name, index) in ROLE_MAP.items():
        color = role(name, index)
        if color:
            colors[key] = color
    return colors


def apply_colors(config: dict, colors: dict[str, str]) -> dict:
    display = config.get("display")
    if isinstance(display, dict):
        color = display.setdefault("color", {})
        if isinstance(color, dict) and "keys" in colors:
            color["keys"] = colors["keys"]
    for module in config.get("modules", []):
        if not isinstance(module, dict):
            continue
        key = module.get("key")
        if isinstance(key, str) and key in colors:
            module["keyColor"] = colors[key]
            if key == "font":
                module.pop("outputColor", None)
    return config


def main() -> None:
    colors = load_colors()
    if not colors:
        return
    try:
        config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return
    updated = json.dumps(apply_colors(config, colors), indent=2, ensure_ascii=False) + "\n"
    if CONFIG_PATH.exists() and CONFIG_PATH.read_text(encoding="utf-8") == updated:
        return
    CONFIG_PATH.write_text(updated, encoding="utf-8")


if __name__ == "__main__":
    main()
