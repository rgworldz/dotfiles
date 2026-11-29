# Handoff

## Current state

- Kitty configuration source is this directory (`~/dotfiles/kitty/.config/kitty/`). Live dir `~/.config/kitty` is not tree-folded: `kitty.conf` and `scene-theme.conf` are symlinks into this tree. `docs/` exists only here.
- Kitty version checked: 0.51.1.
- Shell: `shell fish`. Shell integration: `enabled no-sudo`.
- Font: JetBrainsMono Nerd Font Mono, size 14 (`bold` / `italic` / `bold_italic` are `auto`).
- `copy_on_select clipboard` is configured and was confirmed working after troubleshooting.
- Appearance: `background_opacity 0.80`, `background_blur 60`, `window_padding_width 8`, `hide_window_decorations no`. The titlebar is tinted by `macos_titlebar_color` from the active theme.
- Theme: `kitty.conf` includes `scene-theme.conf`, managed by Scene (currently Osaka Jade 1.0.0, dark). Scene overwrites that file. Do not put theme colors in `kitty.conf`.
- `cursor_trail_color none` overrides Scene's hardcoded trail color so the trail follows the theme cursor color.
- Cursor: beam, thickness 3, no blink, unfocused shape underline, `cursor_trail 1`, `focus_follows_mouse yes`.
- Tab bar: Kitty defaults except `tab_bar_edge top`. No `tab_bar.py`. Tab colors come from `scene-theme.conf`.
- Keys (macOS Alt is Option): `Alt+T` new tab, `Alt+W` close tab, `Alt+D` close window/pane (like typing `exit`), `Alt+Shift+Z` toggle stack layout, `Alt+1`–`Alt+4` goto tab.
- `allow_remote_control yes`. `listen_on unix:${TMPDIR}/kitty-{kitty_pid}.sock` is set for SketchyBar's active session title.
- Not part of this tree, and not included by `kitty.conf`: `~/.config/kitty/current-theme.conf` (old Nord theme) and `~/.config/kitty/kitty.conf.bak` (short older snippet, Maple Mono). Safe to ignore; they do not affect the running config.

## Recent work

- Removed `tab_bar.py` and the custom tab-bar overrides. Tab bar is Kitty defaults except `tab_bar_edge top`. Colors still follow `scene-theme.conf`. Reloaded the running Kitty with `SIGUSR1`.
- Removed the stale `current-theme.conf` include and hardcoded Nord `cursor`, `cursor_text_color`, and tab color overrides from `kitty.conf` so tabs and cursor follow `scene-theme.conf`.
- Added `Alt+D` → `close_window` (last pane closes the tab; last tab quits Kitty).
- Investigated copy-on-select. The setting was valid; reloading Kitty and selecting with the mouse resolved it.
- Added `Alt+T` / `Alt+W` for new tab and close tab.
- Restored window decorations (`hide_window_decorations no`).

## Next step

- Update this file after substantial Kitty configuration work.
- After further edits, reload Kitty with `Cmd+Ctrl+,` or `kill -SIGUSR1 $(pgrep -x kitty)`.
- Optional: delete the unused live-dir leftovers `~/.config/kitty/current-theme.conf` and `~/.config/kitty/kitty.conf.bak`.
