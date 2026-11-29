# Handoff: Scene Theme Sync for Starship & eza

**Date:** 2026-11-29  
**Goal:** Automatically sync Starship prompt and `eza` (`ls`, `lsa`, `lt`, `lta`) colors with the **Scene** macOS app (`InsaneArts/scene`) on theme changes.

## Current state

- Active Starship palette is `scene` (only palette in `starship.toml`; `[palettes.nord]` is gone).
- `~/.config/starship/` is a real directory (`--no-folding`). These files are Stow symlinks into `~/dotfiles/starship/.config/starship/`:
  - `starship.toml`
  - `scene-update.sh` (mode `0755`)
  - `docs/handoff.md`
- `scene-update.sh` exits 0 when `SCENE_EVENT=restore`, or when background, foreground, and accent cannot be resolved. It does not fall back to a hardcoded palette.
- Colors come from `$SCENE_BACKGROUND`, `$SCENE_FOREGROUND`, `$SCENE_ACCENT`, and `$SCENE_ANSI_1`–`$SCENE_ANSI_8`, then `~/.config/scene/theme.json` (`variants[appearance].{interface,terminal}`).
- The script rewrites `[palettes.scene]` through `os.path.realpath()` so the Stow symlink is kept, and writes `~/.config/eza/theme.yml` (`colourful`, `filekinds`, `perms`, `git`). That theme file is generated and is not stowed.
- Fish sets `STARSHIP_CONFIG` and `EZA_CONFIG_DIR` in `~/dotfiles/fish/.config/fish/config.fish`. `eza` aliases are `ls`, `lsa`, `lt`, and `lta`.

## Verification

- `sh -n ~/.config/starship/scene-update.sh` passed after the Stow move.
- An earlier run of the script wrote `~/.config/eza/theme.yml` and updated `[palettes.scene]` from `~/.config/scene/theme.json`.
- `EZA_CONFIG_DIR=/Users/rg8/.config/eza eza -lh --group-directories-first --icons=auto --color=always /Users/rg8/.config/starship` exited 0.
- `stow -d ~/dotfiles -t ~ --no-folding starship` linked `scene-update.sh` and `docs/handoff.md`. `starship.toml` was already linked.
- `starship.toml` TOML syntax validated via Python `tomllib`, with all 10 `[palettes.scene]` keys verified in use.

## Remaining

1. **Register the hook in Scene:** Scene → Settings → Scripts → add `/Users/rg8/.config/starship/scene-update.sh`. Nothing under `~/.config/scene/` registers it yet (only `theme.json` is there).
2. **Reload Fish:** `source ~/.config/fish/config.fish` (or `reload`) in existing sessions so `EZA_CONFIG_DIR` is set.
3. Dotfiles changes are uncommitted.
