# Handoff: OmniWM Scene Theme Sync (Full Palette)

## Session Metadata
- Created: 2026-12-07 11:04:47
- Project: /Users/rg8/dotfiles/omniwm/.config/omniwm
- Branch: main
- Session duration: ~25 minutes

## Recent Commits (for context)
  - 83aeccd omniwm: reduce animation speed and disable hover previews for CPU
  - 13fd51b omniwm: disable workspaces trail animation to reduce CPU usage
  - 4f30f72 omniwm: add handoff for workspaces trail override
  - c781948 omniwm: remove currency shell app
  - 5bd3bde omniwm: track config; fork workspaces widget with tunable jelly trail

## Handoff Chain

- **Continues from**: [2026-12-05-124800-scene-border-theme-sync.md](./2026-12-05-124800-scene-border-theme-sync.md)
  - Previous title: OmniWM Window Border Scene Theme Sync
- **Supersedes**: None

> Review the previous handoff for full context before filling this one.

## Current State Summary

The previous session synced only `borders.color` from Scene's `~/.config/scene/theme.json`. This session expanded that into a full palette sync: the launchd-watched script now updates native OmniWM borders (solid, dark, floating, gradient, glow), Overview colors, and workspace-bar accent/text, mirrors the existing color sections into the tracked `settings.toml`, generates `~/.config/omniwm/shell/themes/scene.luau`, and points the active OmniShell profile (`wayline`) at `theme = "scene"`. The script has been run against the live config, passes syntax checks, is idempotent, and the launchd job exits 0. Visual confirmation that OmniShell repainted without a restart is still pending.

## Codebase Understanding

## Architecture Overview

- OmniWM reads `~/.config/omniwm/settings.luau` as the authoritative config. `settings.toml` is a legacy/tracked export and is *not* what the running app reads.
- The native window-manager colors live in `settings.luau` under `borders`, `overview`, and `workspaceBar`. Border and gradient colors support separate light (`color`, `gradient.start/end`) and dark (`darkColor`, `gradient.dark.start/end`) variants.
- OmniShell has its own palette system. A theme file under `~/.config/omniwm/shell/themes/<name>.luau` exports `light` and `dark` role tables. The active profile is selected in `~/.config/omniwm/shell/shell.luau` via `profile = "<name>"`; per-profile overrides live in `profiles.<name>`.
- Scene writes `~/.config/scene/theme.json` (format 1) with `appearance` and `variants.<dark|light>.{interface,terminal.ansi}`. The existing launchd agent watches that file and runs `sync-border-theme.py`.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `sync-border-theme.py` | Launchd-run sync script | Now builds light/dark palettes and updates all OmniWM colors + OmniShell theme |
| `settings.toml` | Tracked legacy export | Color sections mirrored for version control; not read by current OmniWM |
| `/Users/rg8/.config/omniwm/settings.luau` | Live authoritative OmniWM config | Receives native border/Overview/workspace-bar colors |
| `/Users/rg8/.config/omniwm/shell/shell.luau` | Live OmniShell profile config | Active profile `wayline` now has `theme = "scene"`; file is real, not Stow-tracked |
| `/Users/rg8/.config/omniwm/shell/themes/scene.luau` | Generated OmniShell palette | Produced from Scene's variants on every run |
| `/Users/rg8/.config/scene/theme.json` | Scene source of truth | launchd `WatchPaths` target |
| `/Users/rg8/Library/LaunchAgents/com.rg8.omniwm-border-sync.plist` | launchd agent | Runs `/usr/bin/python3 sync-border-theme.py` at load and on theme.json change |

## Key Patterns Discovered

- `settings.luau` is machine-generated with four-space indentation and alphabetically grouped keys. Prefer indentation-aware block edits; do not assume a fixed line number.
- Lua reserves `end`, so gradient endpoints are written as `["end"]`, not `end`. Any generic editor must preserve that spelling.
- The generated OmniShell theme format is a simple Lua table:
  ```lua
  return {
      light = { background = "#...", accent = "#...", ... },
      dark  = { background = "#...", accent = "#...", ... },
  }
  ```
- The app supports `from __future__ import annotations` under system Python 3.9; keep that if adding modern type hints.
- Scene's ANSI array is index-based: 1 red, 2 green, 3 yellow, 4 blue, 5 magenta, 6 cyan, 8 bright black.

## Work Completed

## Tasks Finished

- [x] Expanded `sync-border-theme.py` from border-only to full palette sync.
- [x] Added light/dark palette derivation from Scene's `variants` and active `appearance`.
- [x] Synced native `borders.color`, `darkColor`, `floatingColor`, `floatingDarkColor`, gradient base/dark endpoints, and glow colors.
- [x] Synced Overview backdrop and normal/hovered/selected window borders.
- [x] Synced workspace-bar `accentColor` and `textColor`.
- [x] Mirrored existing color sections into tracked `settings.toml`.
- [x] Generated `~/.config/omniwm/shell/themes/scene.luau` with all OmniShell roles.
- [x] Set the active `wayline` profile to `theme = "scene"` in live `shell.luau`.
- [x] Preserved user-set alpha values while changing RGB.
- [x] Added graceful no-op handling for missing/partial Scene JSON.
- [x] Verified Lua syntax with `lua` after stripping the `OmniWMSettings` annotation.
- [x] Verified idempotence and launchd execution (exit 0).

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `sync-border-theme.py` | Rewritten to build palettes, edit `settings.luau`/`settings.toml`, generate OmniShell theme, and select it | Full Scene-following behavior while keeping the existing launchd path stable |
| `settings.toml` | Updated `borders.color`, gradient endpoints, Overview backdrop and window borders | Keep tracked legacy export aligned with the live config |
| `/Users/rg8/.config/omniwm/settings.luau` | Added/updated border dark/floating/gradient/glow colors, Overview colors, workspace-bar accent/text | Live native OmniWM appearance |
| `/Users/rg8/.config/omniwm/shell/shell.luau` | Added `theme = "scene"` to `profiles.wayline` | Make the active OmniShell palette follow Scene |
| `/Users/rg8/.config/omniwm/shell/themes/scene.luau` | New generated palette file | OmniShell color roles derived from Scene |

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Sync everything | Borders only, native only, OmniShell only, everything | User explicitly selected "Everything (Recommended)" |
| Map floating borders to Scene `cursor` | accent, muted, cursor, warning | Gives floating windows a distinct non-accent highlight |
| Gradient endpoint uses Scene cyan (`ansi[6]`) with accent start | accent→accent, accent→success, accent→cursor | Jade→teal matches the Osaka Jade palette and remains visible |
| Overview uses Scene's active appearance only | always dark, always light, active | Schema has one set of Overview colors; active Scene appearance is the best match |
| Only override the active profile's theme | all profiles, active only | Avoids clobbering per-profile palette choices the user may switch back to |
| Keep the script filename and launchd label | rename to `sync-scene-theme.py` | Avoids breaking the existing loaded agent; behavior is documented here |

## Pending Work

## Immediate Next Steps

1. Visually confirm the OmniShell bar and native borders/Overview use the Scene palette. If the shell did not hot-reload, restart OmniWM once and re-check.
2. Decide whether non-active OmniShell profiles should also be forced to `scene`, or remain user-selectable.
3. If desired, rename `sync-border-theme.py` and the launchd label to `sync-scene-theme` and update the plist with `launchctl bootout`/`bootstrap`.

## Blockers/Open Questions

- [ ] Is OmniWM hot-reloading `~/.config/omniwm/shell/themes/scene.luau` when it changes, or only `settings.luau`? Not verified without UI access.
- [ ] Should the tracked `settings.toml` gain `workspaceBar.accentColor`/`textColor` and dark/floating border sections? It is a legacy export, so this was intentionally left alone.

## Deferred Items

- Adding `darkColor`/`floatingColor`/workspace-bar color keys to `settings.toml` (legacy format; not read by current OmniWM).
- Renaming the script/launchd agent (functionality first; avoids service churn).
- Creating a tracked copy of `scene.luau` (it is generated, not source-controlled).

## Context for Resuming Agent

## Important Context

- **Authoritative config is `~/.config/omniwm/settings.luau`**, not `settings.toml`. Always inspect the Luau file when debugging live behavior.
- The active OmniShell profile at handoff time is `wayline`, configured in `~/.config/omniwm/shell/shell.luau`. That file is a real file, not a Stow symlink, so edits there are not in git.
- The script is intentionally triggered only by `~/.config/scene/theme.json`. It writes `settings.luau`, `settings.toml`, `shell.luau`, and `~/.config/omniwm/shell/themes/scene.luau`; do not add those paths to launchd `WatchPaths` or it will loop.
- `~/.config/omniwm/settings.luau` is mode `600`; `Path.write_text()` in place preserves the mode.
- OmniWM 0.9.0 bundles `omniwm-config.d.luau` and supports `borders.darkColor`, `floatingColor`, `floatingDarkColor`, `glow.color/darkColor`, `gradient.dark`, `workspaceBar.accentColor`, and `textColor`. Verify against `/Applications/OmniWM.app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources/omniwm-config.d.luau` before assuming a key is unsupported.
- `omniwmctl` is installed but IPC is disabled (`ipcEnabled = false`), so CLI theme application is not available.
- The working tree already had unrelated user changes (`/Users/rg8/dotfiles/omniwm/.config/omniwm/shell/lib/look.luau`, handoffs, calendar/apple-menu files) before this session. Do not revert or stage them as part of this work.

## Assumptions Made

- Scene is the intended source of truth for every OmniWM color; the user selected the "Everything" scope.
- The user prefers a single distinct floating-border color; `interface.cursor` was chosen for that role.
- The generated `scene.luau` under the shell root is discoverable by OmniShell (the existing generated `wallpaper.luau` lives there).
- Alpha values in existing color tables are user preferences and should survive RGB-only syncs.

## Potential Gotchas

- Lua's reserved `end` key must be written as `["end"]`. A generic `end = {` insertion produces invalid Lua.
- `settings.luau` starts with `--!strict` and `local settings: OmniWMSettings = {`; standard `lua` cannot parse it. For syntax checks, replace that line with `local settings = {` first.
- System launchd uses `/usr/bin/python3` 3.9. Keep `from __future__ import annotations`; `tomllib` is not available.
- The OmniShell theme may need a restart or profile reload to be picked up; settings.luau is watched and hot-reloads.
- `settings.toml` is stale in other ways (e.g., gradient enabled, newer keys). Do not "fix" unrelated drift as part of theme work.

## Environment State

## Tools/Services Used

- launchd agent: `gui/501/com.rg8.omniwm-border-sync`, loaded, exit code 0, `RunAtLoad = true`, watches `~/.config/scene/theme.json`.
- OmniWM 0.9.0 running from `/Applications/OmniWM.app`.
- System Python: `/usr/bin/python3` 3.9.6.
- Local `lua` at `/opt/homebrew/bin/lua` used for syntax checks; `luau` CLI not installed.

## Active Processes

- OmniWM app process is running.
- No dev servers or watchers were started by this session.

## Environment Variables

- Script honors `SCENE_THEME_JSON`, `OMNIWM_SETTINGS_LUAU`, `OMNIWM_SETTINGS_TOML`, `OMNIWM_SHELL_LUAU`, `OMNIWM_SHELL_THEME` for isolated testing.
- `SCENE_EVENT` is used by Scene's Starship hook, not by this OmniWM sync script.

## Related Resources

- Previous handoff: `2026-12-05-124800-scene-border-theme-sync.md`
- OmniWM settings reference: https://omniwm.app/config/settings-reference/
- OmniShell profiles/palettes docs: https://omniwm.app/omnishell/configuration/profiles-palettes/
- OmniWM source: https://github.com/OmniNull/OmniWM
- Live Scene theme: `~/.config/scene/theme.json`
- Generated shell palette: `~/.config/omniwm/shell/themes/scene.luau`

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
