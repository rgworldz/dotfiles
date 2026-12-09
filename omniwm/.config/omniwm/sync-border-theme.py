#!/usr/bin/env python3
"""Sync OmniWM colors and the OmniShell palette from Scene's theme.json.

The script reads ~/.config/scene/theme.json (format 1), builds light/dark
palettes from its variants, then:
  * updates the native OmniWM colors in settings.luau (borders, gradient,
    glow, floating borders, Overview, workspace bar accent/text);
  * mirrors the same colors into the tracked settings.toml export;
  * writes themes/scene.luau for OmniShell and selects it for the active
    OmniShell profile.

It is designed to run from launchd whenever Scene rewrites theme.json.
"""

from __future__ import annotations

import json
import os
import re
from pathlib import Path


def env_path(name: str, default: Path) -> Path:
    value = os.environ.get(name)
    return Path(value).expanduser() if value else default


THEME_PATH = env_path("SCENE_THEME_JSON", Path.home() / ".config/scene/theme.json")
SETTINGS_LUAU = env_path(
    "OMNIWM_SETTINGS_LUAU", Path.home() / ".config/omniwm/settings.luau"
)
SETTINGS_TOML = env_path(
    "OMNIWM_SETTINGS_TOML", Path(__file__).resolve().parent / "settings.toml"
)
SHELL_LUAU = env_path("OMNIWM_SHELL_LUAU", Path.home() / ".config/omniwm/shell/shell.luau")
SHELL_THEME = env_path(
    "OMNIWM_SHELL_THEME",
    Path.home() / ".config/omniwm/shell/themes/scene.luau",
)

THEME_NAME = "scene"

# Roles OmniShell understands. Keeping a stable order makes the generated file
# easy to diff.
SHELL_ROLES = (
    "background",
    "surface",
    "elevatedSurface",
    "foreground",
    "secondaryForeground",
    "mutedForeground",
    "border",
    "accent",
    "accentForeground",
    "success",
    "warning",
    "error",
    "focus",
    "shadow",
    "scrim",
    "badge",
    "red",
    "orange",
    "yellow",
    "green",
    "mint",
    "teal",
    "cyan",
    "blue",
    "indigo",
    "purple",
    "pink",
    "brown",
    "gray",
    "highestSurface",
    "accentContainer",
    "accentContainerForeground",
    "secondaryAccent",
    "secondaryContainer",
    "secondaryContainerForeground",
    "tertiaryAccent",
    "tertiaryContainer",
    "tertiaryContainerForeground",
)


# ---------------------------------------------------------------------------
# Color helpers


def normalize_hex(value: object) -> str | None:
    if not isinstance(value, str):
        return None
    v = value.strip().lower()
    if not v:
        return None
    if not v.startswith("#"):
        v = "#" + v
    if re.fullmatch(r"#[0-9a-f]{6}", v):
        return v
    if re.fullmatch(r"#[0-9a-f]{8}", v):
        return v[:7]
    return None


def hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    h = hex_color.lstrip("#")[:6]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def hex_to_rgb_floats(hex_color: str) -> tuple[float, float, float]:
    r, g, b = hex_to_rgb(hex_color)
    return r / 255.0, g / 255.0, b / 255.0


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{r:02x}{g:02x}{b:02x}"


def blend(c1: str, c2: str, t: float) -> str:
    """Mix c1 towards c2 by t (0..1)."""
    r1, g1, b1 = hex_to_rgb(c1)
    r2, g2, b2 = hex_to_rgb(c2)
    return rgb_to_hex(
        round(r1 + (r2 - r1) * t),
        round(g1 + (g2 - g1) * t),
        round(b1 + (b2 - b1) * t),
    )


def luminance(color: str) -> float:
    r, g, b = (c / 255.0 for c in hex_to_rgb(color))
    r, g, b = (
        c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        for c in (r, g, b)
    )
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast_text(background: str, _light: str, _dark: str) -> str:
    # Pick a text color that stays readable on the accent in either appearance.
    return "#111111" if luminance(background) > 0.2 else "#ffffff"


# ---------------------------------------------------------------------------
# Scene theme parsing


def build_palette(variant: dict, appearance: str) -> dict[str, str]:
    interface = variant.get("interface") or {}
    terminal = variant.get("terminal") or {}
    ansi_raw = terminal.get("ansi") or []
    ansi = (
        [normalize_hex(item) for item in ansi_raw]
        if isinstance(ansi_raw, list)
        else []
    )

    def iface(key: str) -> str | None:
        return normalize_hex(interface.get(key))

    def ansi_at(index: int) -> str | None:
        if index < len(ansi):
            return ansi[index]
        return None

    background = (
        iface("background")
        or normalize_hex(terminal.get("background"))
        or ("#111111" if appearance == "dark" else "#f5f5f5")
    )
    foreground = (
        iface("foreground")
        or normalize_hex(terminal.get("foreground"))
        or ("#eeeeee" if appearance == "dark" else "#111111")
    )
    accent = iface("accent") or ansi_at(4) or foreground
    surface = iface("surface") or blend(background, foreground, 0.04)
    elevated = iface("overlay") or blend(background, foreground, 0.10)
    muted = iface("muted") or blend(background, foreground, 0.55)
    border = iface("border") or blend(background, foreground, 0.25)
    selection = iface("selection") or blend(accent, background, 0.70)
    current_line = iface("currentLine") or blend(background, foreground, 0.12)
    cursor = iface("cursor") or normalize_hex(terminal.get("cursor")) or foreground

    red = ansi_at(1) or iface("error") or accent
    green = ansi_at(2) or iface("success") or accent
    yellow = ansi_at(3) or iface("warning") or accent
    blue = ansi_at(4) or iface("info") or accent
    purple = ansi_at(5) or accent
    cyan = ansi_at(6) or iface("info") or accent
    gray = ansi_at(8) or border

    orange = blend(red, yellow, 0.5)
    mint = blend(green, cyan, 0.5)
    teal = blend(cyan, green, 0.5)
    indigo = blend(blue, purple, 0.4)
    pink = blend(purple, red, 0.5)
    brown = blend(orange, background, 0.35)

    palette = {
        "background": background,
        "surface": surface,
        "elevatedSurface": elevated,
        "foreground": foreground,
        "secondaryForeground": blend(foreground, background, 0.22),
        "mutedForeground": muted,
        "border": border,
        "accent": accent,
        "accentForeground": contrast_text(accent, foreground, background),
        "success": green,
        "warning": yellow,
        "error": red,
        "focus": accent,
        "shadow": "#000000",
        "scrim": background + "66",
        "badge": red,
        "red": red,
        "orange": orange,
        "yellow": yellow,
        "green": green,
        "mint": mint,
        "teal": teal,
        "cyan": cyan,
        "blue": blue,
        "indigo": indigo,
        "purple": purple,
        "pink": pink,
        "brown": brown,
        "gray": gray,
        "highestSurface": elevated,
        "accentContainer": selection,
        "accentContainerForeground": foreground,
        "secondaryAccent": muted,
        "secondaryContainer": current_line,
        "secondaryContainerForeground": foreground,
        "tertiaryAccent": purple,
        "tertiaryContainer": blend(purple, background, 0.75),
        "tertiaryContainerForeground": foreground,
        # Extra roles used by the native OmniWM appearance.
        "cursor": cursor,
        "gradientEnd": cyan if cyan != accent else mint,
    }
    return palette


def load_palettes() -> tuple[dict[str, str], dict[str, str], dict[str, str]] | None:
    """Return (light, dark, active) palettes, or None if Scene has no theme."""
    if not THEME_PATH.exists():
        return None

    try:
        data = json.loads(THEME_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        # Scene rewrites this file; ignore a transient partial read.
        return None
    variants = data.get("variants") or {}
    if not isinstance(variants, dict) or not variants:
        return None

    fallback = next(iter(v for v in variants.values() if isinstance(v, dict)), None)
    if fallback is None:
        return None

    dark_variant = variants.get("dark") if isinstance(variants.get("dark"), dict) else fallback
    light_variant = (
        variants.get("light") if isinstance(variants.get("light"), dict) else fallback
    )

    dark = build_palette(dark_variant, "dark")
    light = build_palette(light_variant, "light")
    appearance = str(data.get("appearance") or "dark").lower()
    active = light if appearance == "light" else dark
    return light, dark, active


# ---------------------------------------------------------------------------
# settings.luau editing


def find_table_block(
    lines: list[str],
    key: str,
    start: int = 0,
    end: int | None = None,
    indent: int | None = None,
) -> tuple[int, int] | None:
    """Find `key = {` and its matching closer, honoring indentation."""
    if end is None:
        end = len(lines)
    open_re = re.compile(rf"^(\s*){re.escape(key)} = \{{ *$")
    for index in range(start, end):
        match = open_re.match(lines[index])
        if not match:
            continue
        line_indent = len(match.group(1))
        if indent is not None and line_indent != indent:
            continue
        close_re = re.compile(rf"^\s{{{line_indent}}}\}},? *$")
        for close_index in range(index + 1, end):
            if close_re.match(lines[close_index]):
                return index, close_index
        return None
    return None


def line_indent(line: str) -> int:
    return len(line) - len(line.lstrip(" "))


def lua_number(value: float) -> str:
    if value == int(value):
        return str(int(value))
    return f"{value:.12f}".rstrip("0").rstrip(".")


def lua_color_body(hex_color: str, alpha: float, indent: str) -> list[str]:
    r, g, b = hex_to_rgb_floats(hex_color)
    return [
        f"{indent}alpha = {lua_number(alpha)},\n",
        f"{indent}blue = {b:.12f},\n",
        f"{indent}green = {g:.12f},\n",
        f"{indent}red = {r:.12f},\n",
    ]


def color_table_lines(
    key: str, hex_color: str, alpha: float, indent: str
) -> list[str]:
    return (
        [f"{indent}{key} = {{\n"]
        + lua_color_body(hex_color, alpha, indent + "    ")
        + [f"{indent}}},\n"]
    )


def existing_alpha(lines: list[str], open_index: int, close_index: int, default: float) -> float:
    """Keep a user's alpha value when only the RGB color is being synced."""
    for index in range(open_index + 1, close_index):
        match = re.match(r"^\s*alpha = ([0-9.]+),", lines[index])
        if match:
            try:
                return float(match.group(1))
            except ValueError:
                return default
    return default


def set_child_color(
    lines: list[str], parent_key: str, child_key: str, hex_color: str, alpha: float
) -> bool:
    parent = find_table_block(lines, parent_key)
    if parent is None:
        return False
    parent_indent = line_indent(lines[parent[0]])
    child_indent = parent_indent + 4
    child = find_table_block(
        lines, child_key, parent[0] + 1, parent[1], indent=child_indent
    )
    if child is not None:
        alpha = existing_alpha(lines, child[0], child[1], alpha)
        lines[child[0] + 1 : child[1]] = lua_color_body(
            hex_color, alpha, " " * (child_indent + 4)
        )
    else:
        lines[parent[1] : parent[1]] = color_table_lines(
            child_key, hex_color, alpha, " " * child_indent
        )
    return True


def set_gradient_dark(
    lines: list[str], start_hex: str, end_hex: str, alpha: float
) -> bool:
    gradient = find_table_block(lines, "gradient")
    if gradient is None:
        return False
    gradient_indent = line_indent(lines[gradient[0]])
    dark_indent = gradient_indent + 4
    child_indent = " " * (gradient_indent + 8)

    start_alpha = alpha
    end_alpha = alpha
    dark = find_table_block(
        lines, "dark", gradient[0] + 1, gradient[1], indent=dark_indent
    )
    if dark is not None:
        end_block = find_table_block(
            lines, '["end"]', dark[0] + 1, dark[1], indent=dark_indent + 4
        )
        start_block = find_table_block(
            lines, "start", dark[0] + 1, dark[1], indent=dark_indent + 4
        )
        if end_block is not None:
            end_alpha = existing_alpha(lines, end_block[0], end_block[1], alpha)
        if start_block is not None:
            start_alpha = existing_alpha(lines, start_block[0], start_block[1], alpha)

    new_block = (
        [f"{' ' * dark_indent}dark = {{\n"]
        + color_table_lines('["end"]', end_hex, end_alpha, child_indent)
        + color_table_lines("start", start_hex, start_alpha, child_indent)
        + [f"{' ' * dark_indent}}},\n"]
    )
    if dark is not None:
        lines[dark[0] : dark[1] + 1] = new_block
    else:
        lines[gradient[1] : gradient[1]] = new_block
    return True


def update_settings_luau(
    text: str,
    light: dict[str, str],
    dark: dict[str, str],
    active: dict[str, str],
) -> str:
    lines = text.splitlines(keepends=True)

    # Borders: base (light) and dark variants.
    set_child_color(lines, "borders", "color", light["accent"], 1.0)
    set_child_color(lines, "borders", "darkColor", dark["accent"], 1.0)
    set_child_color(lines, "borders", "floatingColor", light["cursor"], 1.0)
    set_child_color(lines, "borders", "floatingDarkColor", dark["cursor"], 1.0)
    set_child_color(lines, "gradient", "start", light["accent"], 1.0)
    set_child_color(lines, "gradient", '["end"]', light["gradientEnd"], 1.0)
    set_gradient_dark(lines, dark["accent"], dark["gradientEnd"], 1.0)
    set_child_color(lines, "glow", "color", light["accent"], 1.0)
    set_child_color(lines, "glow", "darkColor", dark["accent"], 1.0)

    # Overview uses one palette (the appearance Scene is currently showing).
    set_child_color(lines, "overview", "backdrop", active["background"], 0.0)
    set_child_color(lines, "windowBorders", "normal", active["border"], 0.5)
    set_child_color(lines, "windowBorders", "hovered", active["accent"], 1.0)
    set_child_color(lines, "windowBorders", "selected", active["accent"], 1.0)

    # Workspace bar accent and text.
    set_child_color(lines, "workspaceBar", "accentColor", active["accent"], 1.0)
    set_child_color(lines, "workspaceBar", "textColor", active["foreground"], 1.0)

    return "".join(lines)


# ---------------------------------------------------------------------------
# settings.toml editing


def toml_number(value: float) -> str:
    if value == int(value):
        return f"{int(value)}.0"
    return f"{value:.12f}".rstrip("0").rstrip(".")


def replace_toml_color(
    text: str, section: str, hex_color: str, alpha: float
) -> str:
    pattern = re.compile(
        rf"(\[{re.escape(section)}\]\n)(?:[a-z]+ = [^\n]+\n)+", re.MULTILINE
    )
    replacement = (
        rf"\g<1>alpha = {toml_number(alpha)}\n"
        rf"blue = {hex_to_rgb_floats(hex_color)[2]:.12f}\n"
        rf"green = {hex_to_rgb_floats(hex_color)[1]:.12f}\n"
        rf"red = {hex_to_rgb_floats(hex_color)[0]:.12f}\n"
    )
    return pattern.sub(replacement, text, count=1)


def update_settings_toml(
    text: str,
    light: dict[str, str],
    dark: dict[str, str],
    active: dict[str, str],
) -> str:
    # The TOML export is not read by current OmniWM builds, but keep the
    # existing color values in sync so the tracked file does not drift.
    text = replace_toml_color(text, "borders.color", active["accent"], 1.0)
    text = replace_toml_color(text, "borders.gradient.start", active["accent"], 1.0)
    text = replace_toml_color(
        text, "borders.gradient.end", active["gradientEnd"], 1.0
    )
    text = replace_toml_color(text, "overview.backdrop", active["background"], 0.0)
    text = replace_toml_color(
        text, "overview.windowBorders.normal", active["border"], 0.5
    )
    text = replace_toml_color(
        text, "overview.windowBorders.hovered", active["accent"], 1.0
    )
    text = replace_toml_color(
        text, "overview.windowBorders.selected", active["accent"], 1.0
    )
    return text


# ---------------------------------------------------------------------------
# OmniShell palette + profile theme


def render_shell_theme(light: dict[str, str], dark: dict[str, str]) -> str:
    lines = ["return {\n"]
    for name, palette in (("light", light), ("dark", dark)):
        lines.append(f"    {name} = {{\n")
        for role in SHELL_ROLES:
            lines.append(f'        {role} = "{palette[role]}",\n')
        lines.append("    },\n")
    lines.append("}\n")
    return "".join(lines)


def active_profile(text: str) -> str | None:
    match = re.search(r'^\s*profile = "([^"]+)"', text, re.MULTILINE)
    return match.group(1) if match else None


def set_widget_option(text: str, widget_key: str, option_key: str, value: str) -> str:
    """Set one option on a widget inside the active OmniShell profile."""
    profile = active_profile(text)
    if not profile:
        return text
    lines = text.splitlines(keepends=True)
    profiles = find_table_block(lines, "profiles")
    if profiles is None:
        return text

    profiles_indent = line_indent(lines[profiles[0]])
    profile_indent = profiles_indent + 4
    profile_block = find_table_block(
        lines, profile, profiles[0] + 1, profiles[1], indent=profile_indent
    )
    if profile_block is None:
        return text

    widgets = find_table_block(
        lines, "widgets", profile_block[0] + 1, profile_block[1], indent=profile_indent + 4
    )
    if widgets is None:
        indent = " " * (profile_indent + 4)
        lines[profile_block[1] : profile_block[1]] = [
            f"{indent}widgets = {{\n",
            f"{indent}    {widget_key} = {{\n",
            f'{indent}        {option_key} = "{value}",\n',
            f"{indent}    }},\n",
            f"{indent}}},\n",
        ]
        return "".join(lines)

    widgets_indent = line_indent(lines[widgets[0]])
    widget = find_table_block(
        lines, widget_key, widgets[0] + 1, widgets[1], indent=widgets_indent + 4
    )
    if widget is None:
        indent = " " * (widgets_indent + 4)
        lines[widgets[1] : widgets[1]] = [
            f"{indent}{widget_key} = {{\n",
            f'{indent}    {option_key} = "{value}",\n',
            f"{indent}}},\n",
        ]
        return "".join(lines)

    widget_indent = line_indent(lines[widget[0]])
    option_indent = " " * (widget_indent + 4)
    for index in range(widget[0] + 1, widget[1]):
        if re.match(
            rf"^{re.escape(option_indent)}{re.escape(option_key)} = ", lines[index]
        ):
            lines[index] = f'{option_indent}{option_key} = "{value}",\n'
            break
    else:
        lines.insert(widget[0] + 1, f'{option_indent}{option_key} = "{value}",\n')
    return "".join(lines)


def update_shell_luau(text: str) -> str:
    profile = active_profile(text)
    if not profile:
        return text

    lines = text.splitlines(keepends=True)
    profiles = find_table_block(lines, "profiles")
    if profiles is None:
        return text

    profiles_indent = line_indent(lines[profiles[0]])
    profile_indent = profiles_indent + 4
    profile_block = find_table_block(
        lines, profile, profiles[0] + 1, profiles[1], indent=profile_indent
    )

    if profile_block is not None:
        theme_indent = " " * (profile_indent + 4)
        for index in range(profile_block[0] + 1, profile_block[1]):
            if re.match(rf"^{theme_indent}theme = ", lines[index]):
                lines[index] = f'{theme_indent}theme = "{THEME_NAME}",\n'
                break
        else:
            lines.insert(
                profile_block[0] + 1,
                f'{theme_indent}theme = "{THEME_NAME}",\n',
            )
    else:
        indent = " " * profile_indent
        lines[profiles[1] : profiles[1]] = [
            f"{indent}{profile} = {{\n",
            f'{indent}    theme = "{THEME_NAME}",\n',
            f"{indent}}},\n",
        ]

    return "".join(lines)


# ---------------------------------------------------------------------------
# Main


def write_if_changed(path: Path, content: str) -> bool:
    if path.exists() and path.read_text(encoding="utf-8") == content:
        return False
    path.write_text(content, encoding="utf-8")
    return True


def main() -> None:
    palettes = load_palettes()
    if palettes is None:
        return
    light, dark, active = palettes

    if SETTINGS_LUAU.exists():
        original = SETTINGS_LUAU.read_text(encoding="utf-8")
        updated = update_settings_luau(original, light, dark, active)
        if updated != original:
            SETTINGS_LUAU.write_text(updated, encoding="utf-8")

    if SETTINGS_TOML.exists():
        original = SETTINGS_TOML.read_text(encoding="utf-8")
        updated = update_settings_toml(original, light, dark, active)
        if updated != original:
            SETTINGS_TOML.write_text(updated, encoding="utf-8")

    theme_text = render_shell_theme(light, dark)
    SHELL_THEME.parent.mkdir(parents=True, exist_ok=True)
    write_if_changed(SHELL_THEME, theme_text)

    if SHELL_LUAU.exists():
        original = SHELL_LUAU.read_text(encoding="utf-8")
        updated = update_shell_luau(original)
        # The OmniWM bar glyph follows Scene's text color so it never falls back
        # to the built-in terracotta when the palette changes.
        updated = set_widget_option(
            updated, "omniwm", "iconColor", active["foreground"] + "ff"
        )
        if updated != original:
            SHELL_LUAU.write_text(updated, encoding="utf-8")


if __name__ == "__main__":
    main()
