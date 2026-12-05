#!/usr/bin/env python3
"""Sync OmniWM [borders.color] in settings.toml from Scene's theme.json."""

import json
import re
from pathlib import Path

THEME_PATH = Path.home() / ".config/scene/theme.json"
SETTINGS_TOML = Path("/Users/rg8/dotfiles/omniwm/.config/omniwm/settings.toml")
SETTINGS_LUAU = Path.home() / ".config/omniwm/settings.luau"


def hex_to_rgb_floats(hex_color: str) -> tuple[float, float, float]:
    h = hex_color.lstrip("#")
    if len(h) not in (6, 8):
        raise ValueError(f"Unsupported hex color: {hex_color}")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return r, g, b


def main() -> None:
    if not THEME_PATH.exists():
        return

    data = json.loads(THEME_PATH.read_text(encoding="utf-8"))
    appearance = data.get("appearance", "dark")
    variants = data.get("variants", {})
    variant = variants.get(appearance) or next(iter(variants.values()), {})
    accent = variant.get("interface", {}).get("accent")
    if not accent:
        return

    r, g, b = hex_to_rgb_floats(accent)

    if SETTINGS_LUAU.exists():
        luau_text = SETTINGS_LUAU.read_text(encoding="utf-8")
        luau_pattern = re.compile(
            r"(borders = \{\n"
            r"\s+color = \{\n"
            r"\s+alpha = [^\n]+,\n"
            r"\s+blue = )[^\n]+(,\n"
            r"\s+green = )[^\n]+(,\n"
            r"\s+red = )[^\n]+(,\n"
            r"\s+\},)",
            re.MULTILINE,
        )
        luau_repl = rf"\g<1>{b:.12f}\g<2>{g:.12f}\g<3>{r:.12f}\g<4>"
        new_luau, count = luau_pattern.subn(luau_repl, luau_text, count=1)
        if count == 1 and new_luau != luau_text:
            SETTINGS_LUAU.write_text(new_luau, encoding="utf-8")

    if SETTINGS_TOML.exists():
        text = SETTINGS_TOML.read_text(encoding="utf-8")
        pattern = re.compile(
            r"(\[borders\.color\]\n"
            r"alpha = [^\n]+\n"
            r"blue = )[^\n]+(\n"
            r"green = )[^\n]+(\n"
            r"red = )[^\n]+",
            re.MULTILINE,
        )
        replacement = rf"\g<1>{b:.12f}\g<2>{g:.12f}\g<3>{r:.12f}"
        new_text, count = pattern.subn(replacement, text, count=1)
        if count == 1 and new_text != text:
            SETTINGS_TOML.write_text(new_text, encoding="utf-8")


if __name__ == "__main__":
    main()
