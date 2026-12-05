# Handoff: OmniWM Window Border Scene Theme Sync

**Date:** 2026-12-05
**Workspace:** `/Users/rg8/dotfiles/omniwm/.config/omniwm`

## Summary
Configured OmniWM window border color to automatically track the active Scene theme (`~/.config/scene/theme.json`).

## Root Cause
- OmniWM reads `~/.config/omniwm/settings.luau` (not `settings.toml`), where `borders.color` was set to `"accent"` instead of an RGBA table, causing OmniWM to reject the file and fall back to the previous Nord color in memory.
- OmniWM has no built-in setting for `[borders]` to follow Scene/wallpaper themes.

## Changes Made
1. **Fixed `~/.config/omniwm/settings.luau` (lines 60–66)**: Replaced `color = "accent"` with a valid `{ alpha, blue, green, red }` table using Osaka Jade's accent (`#509475`).
2. **Created `/Users/rg8/dotfiles/omniwm/.config/omniwm/sync-border-theme.py`**: Reads `variants.<appearance>.interface.accent` from `~/.config/scene/theme.json` and updates `borders.color` in both `~/.config/omniwm/settings.luau` and `/Users/rg8/dotfiles/omniwm/.config/omniwm/settings.toml`.
3. **Created & loaded `~/Library/LaunchAgents/com.rg8.omniwm-border-sync.plist`**: Event-driven `launchd` `WatchPaths` agent watching `~/.config/scene/theme.json` (`RunAtLoad = true`).

## Verification
- `sync-border-theme.py` ran cleanly with exit code 0.
- Confirmed `launchd` `WatchPaths` is event-driven (zero idle CPU/battery).
