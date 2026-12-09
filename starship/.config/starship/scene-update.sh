#!/bin/sh
set -eu

# Scene sets SCENE_EVENT=restore when reverting to original configs.
[ "${SCENE_EVENT:-}" = "restore" ] && exit 0

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:${PATH:-}"

exec python3 - <<'PY'
import json
import os
import re
import shutil
import subprocess

STARSHIP_LINK = os.path.expanduser("~/.config/starship/starship.toml")
EZA_THEME = os.path.expanduser("~/.config/eza/theme.yml")
YAZI_INIT = os.path.expanduser("~/.config/yazi/init.lua")
THEME_JSON = os.path.expanduser("~/.config/scene/theme.json")


def normalize_hex(value: str | None) -> str | None:
    if not value or not isinstance(value, str):
        return None
    v = value.strip()
    if not v.startswith("#"):
        v = "#" + v
    if re.fullmatch(r"#[0-9a-fA-F]{6}", v):
        return v.lower()
    return None


def blend_hex(c1: str, c2: str, t: float) -> str:
    r1, g1, b1 = int(c1[1:3], 16), int(c1[3:5], 16), int(c1[5:7], 16)
    r2, g2, b2 = int(c2[1:3], 16), int(c2[3:5], 16), int(c2[5:7], 16)
    r = round(r1 + (r2 - r1) * t)
    g = round(g1 + (g2 - g1) * t)
    b = round(b1 + (b2 - b1) * t)
    return f"#{r:02x}{g:02x}{b:02x}"


# Load ~/.config/scene/theme.json (format 1: variants[appearance].{interface,terminal})
theme_data: dict = {}
if os.path.exists(THEME_JSON):
    try:
        with open(THEME_JSON, "r", encoding="utf-8") as f:
            theme_data = json.load(f)
    except Exception:
        theme_data = {}

appearance = theme_data.get("appearance", "dark") if isinstance(theme_data, dict) else "dark"
variants = theme_data.get("variants", {}) if isinstance(theme_data, dict) else {}
variant = variants.get(appearance) or next(iter(variants.values()), {}) if isinstance(variants, dict) else {}
iface = variant.get("interface", {}) if isinstance(variant, dict) else {}
term = variant.get("terminal", {}) if isinstance(variant, dict) else {}
ansi = term.get("ansi", []) if isinstance(term, dict) else []


def get_ansi(idx: int) -> str | None:
    env_val = normalize_hex(os.environ.get(f"SCENE_ANSI_{idx}"))
    if env_val:
        return env_val
    if isinstance(ansi, list) and idx < len(ansi):
        return normalize_hex(ansi[idx])
    if isinstance(ansi, dict):
        return normalize_hex(ansi.get(str(idx)) or ansi.get(f"ansi_{idx}") or ansi.get(f"color{idx}"))
    return None


bg = (
    normalize_hex(os.environ.get("SCENE_BACKGROUND"))
    or normalize_hex(term.get("background"))
    or normalize_hex(iface.get("background"))
)
fg = (
    normalize_hex(os.environ.get("SCENE_FOREGROUND"))
    or normalize_hex(term.get("foreground"))
    or normalize_hex(iface.get("foreground"))
)
accent = (
    normalize_hex(os.environ.get("SCENE_ACCENT"))
    or normalize_hex(iface.get("accent"))
    or get_ansi(4)
)

# Require Scene theme colors; do not fall back to hardcoded palettes.
if not bg or not fg or not accent:
    raise SystemExit(0)

red = get_ansi(1) or normalize_hex(iface.get("error")) or accent
green = get_ansi(2) or normalize_hex(iface.get("success")) or accent
yellow = get_ansi(3) or normalize_hex(iface.get("warning")) or accent
blue = get_ansi(4) or normalize_hex(iface.get("info")) or accent
magenta = get_ansi(5) or accent
cyan = get_ansi(6) or accent
muted = normalize_hex(iface.get("muted")) or get_ansi(8) or blend_hex(bg, fg, 0.45)
bright_black = get_ansi(8) or muted
bright_yellow = get_ansi(11) or yellow
selection = normalize_hex(iface.get("selection")) or blend_hex(bg, fg, 0.18)
search = normalize_hex(iface.get("search")) or blend_hex(bg, accent, 0.18)

# 1. Update Starship [palettes.scene]
if os.path.exists(STARSHIP_LINK):
    config_path = os.path.realpath(STARSHIP_LINK)
    palette = {
        "accent_cyan": cyan,
        "accent_green": green,
        "accent_pink": magenta,
        "accent_coral": red,
        "ink_dark": bg,
        "muted_fg": fg,
        "pill_dir": accent,
        "pill_vcs": blend_hex(bg, fg, 0.14),
        "pill_lang": blend_hex(bg, fg, 0.08),
        "pill_time": blend_hex(bg, fg, 0.03),
    }

    new_section = "[palettes.scene]\n" + "\n".join(f'{k} = "{v}"' for k, v in palette.items())
    with open(config_path, "r", encoding="utf-8") as f:
        content = f.read()

    pattern = re.compile(r"\[palettes\.scene\]\n(?:[a-z_]+\s*=\s*\"#[0-9a-fA-F]{6}\"\n?)*")
    if pattern.search(content):
        updated = pattern.sub(new_section + "\n", content, count=1)
    else:
        updated = content.rstrip() + "\n\n" + new_section + "\n"

    if updated != content:
        with open(config_path, "w", encoding="utf-8") as f:
            f.write(updated)


# 2. Update Yazi's yatline powerline palette from Scene's current colors.
if os.path.exists(YAZI_INIT):
    config_path = os.path.realpath(YAZI_INIT)
    yazi_colors = {
        "accent": accent,
        "background": bg,
        "magenta": magenta,
        "red": red,
        "muted_background": blend_hex(bg, fg, 0.14),
        "foreground": fg,
        "deep_background": blend_hex(bg, fg, 0.03),
        "green": green,
        "yellow": yellow,
        "cyan": cyan,
        "muted": muted,
    }
    with open(config_path, "r", encoding="utf-8") as f:
        content = f.read()
    updated = content
    for name, color_value in yazi_colors.items():
        pattern = re.compile(rf'(?m)^(\s*{re.escape(name)}\s*=\s*)"#[0-9a-fA-F]{{6}}"')
        updated = pattern.sub(rf'\g<1>"{color_value}"', updated, count=1)
    if updated != content:
        with open(config_path, "w", encoding="utf-8") as f:
            f.write(updated)

# 3. Update OmniWM's focused-window border from Scene's current accent.
OMNIWM_SETTINGS = os.path.realpath(os.path.expanduser("~/.config/omniwm/settings.toml"))
if os.path.exists(OMNIWM_SETTINGS):
    with open(OMNIWM_SETTINGS, "r", encoding="utf-8") as f:
        content = f.read()
    r, g, b = (int(accent[i:i + 2], 16) / 255 for i in (1, 3, 5))
    color = f"[borders.color]\nalpha = 1.0\nblue = {b:.12g}\ngreen = {g:.12g}\nred = {r:.12g}"
    pattern = re.compile(r"(?m)^\[borders\.color\]\n(?:[^\[]*\n?)")
    updated, count = pattern.subn(color + "\n", content, count=1)
    if count and updated != content:
        with open(OMNIWM_SETTINGS, "w", encoding="utf-8") as f:
            f.write(updated)

# 4. Update eza theme.yml (preserves symlink if stowed)
eza_dir = os.path.dirname(EZA_THEME)
os.makedirs(eza_dir, exist_ok=True)
eza_target = os.path.realpath(EZA_THEME) if os.path.islink(EZA_THEME) else EZA_THEME

eza_yaml = f"""colourful: true

filekinds:
  normal: {{ foreground: "{fg}" }}
  directory: {{ foreground: "{accent}", is_bold: true }}
  symlink: {{ foreground: "{cyan}" }}
  pipe: {{ foreground: "{yellow}" }}
  block_device: {{ foreground: "{yellow}", is_bold: true }}
  char_device: {{ foreground: "{yellow}", is_bold: true }}
  socket: {{ foreground: "{magenta}" }}
  special: {{ foreground: "{magenta}" }}
  executable: {{ foreground: "{green}", is_bold: true }}
  mount_point: {{ foreground: "{blue}", is_bold: true }}

perms:
  user_read: {{ foreground: "{fg}" }}
  user_write: {{ foreground: "{yellow}" }}
  user_execute_file: {{ foreground: "{green}" }}
  user_execute_other: {{ foreground: "{green}" }}
  group_read: {{ foreground: "{fg}" }}
  group_write: {{ foreground: "{yellow}" }}
  group_execute: {{ foreground: "{green}" }}
  other_read: {{ foreground: "{muted}" }}
  other_write: {{ foreground: "{yellow}" }}
  other_execute: {{ foreground: "{green}" }}
  special_user_file: {{ foreground: "{magenta}" }}
  special_other: {{ foreground: "{magenta}" }}
  attribute: {{ foreground: "{muted}" }}

git:
  new: {{ foreground: "{green}" }}
  modified: {{ foreground: "{yellow}" }}
  deleted: {{ foreground: "{red}" }}
  renamed: {{ foreground: "{cyan}" }}
  typechange: {{ foreground: "{cyan}" }}
  ignored: {{ foreground: "{muted}" }}
  conflicted: {{ foreground: "{magenta}", is_bold: true }}
"""

existing_eza = ""
if os.path.exists(eza_target):
    with open(eza_target, "r", encoding="utf-8") as f:
        existing_eza = f.read()

if existing_eza != eza_yaml:
    with open(eza_target, "w", encoding="utf-8") as f:
        f.write(eza_yaml)

# 5. Update fish syntax highlighting so the command line follows Scene's palette.
# Scene has no fish integration of its own, so the universal fish_color_* values
# were left on whatever theme was chosen last (GitHub Dark blue). Set them from
# the same ANSI/interface colors used above.
fish_bin = shutil.which("fish")
if fish_bin:
    fish_colors = [
        ("fish_color_normal", [fg]),
        ("fish_color_command", [cyan]),
        ("fish_color_keyword", [magenta]),
        ("fish_color_param", [fg]),
        ("fish_color_option", [muted]),
        ("fish_color_quote", [bright_yellow]),
        ("fish_color_redirection", [green]),
        ("fish_color_end", [muted]),
        ("fish_color_error", [red]),
        ("fish_color_comment", [bright_black]),
        ("fish_color_operator", [cyan]),
        ("fish_color_escape", [cyan]),
        ("fish_color_autosuggestion", [muted]),
        ("fish_color_cwd", [accent]),
        ("fish_color_user", [green]),
        ("fish_color_host", [cyan]),
        ("fish_color_cancel", [fg]),
        ("fish_color_valid_path", ["--underline"]),
        ("fish_color_selection", [f"--background={selection.lstrip('#')}"]),
        ("fish_color_search_match", [f"--background={search.lstrip('#')}"]),
        ("fish_pager_color_prefix", [cyan, "--bold"]),
        ("fish_pager_color_completion", [fg]),
        ("fish_pager_color_description", [muted]),
        ("fish_pager_color_progress", [accent]),
        ("fish_pager_color_selected_background", [f"--background={selection.lstrip('#')}"]),
    ]
    fish_script = "\n".join(
        f"set -U {name} " + " ".join(f"'{value}'" for value in values)
        for name, values in fish_colors
    )
    subprocess.run([fish_bin, "-c", fish_script], check=False, capture_output=True)
PY
