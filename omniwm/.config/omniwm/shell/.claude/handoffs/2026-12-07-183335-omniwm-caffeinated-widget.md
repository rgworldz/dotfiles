# Handoff: OmniWM Caffeinated Widget

## Session Metadata
- Created: 2026-12-07 18:33:35
- Project: /Users/rg8/dotfiles/omniwm/.config/omniwm/shell
- Branch: main
- Session duration: ~35 minutes

### Recent Commits (for context)
  - 83aeccd omniwm: reduce animation speed and disable hover previews for CPU
  - 13fd51b omniwm: disable workspaces trail animation to reduce CPU usage
  - 4f30f72 omniwm: add handoff for workspaces trail override
  - c781948 omniwm: remove currency shell app
  - 5bd3bde omniwm: track config; fork workspaces widget with tunable jelly trail

## Handoff Chain

- **Continues from**: None (fresh start)
- **Supersedes**: None

> This is the first handoff for this task.

## Current State Summary

Created and styled a custom `caffeinated` widget (`widgets/caffeinated/init.luau`) for OmniWM's Luau shell, added it to `shell.toml` (`trailing` right before `clock`), and symlinked it into `~/.config/omniwm/shell/widgets/caffeinated`. The widget is live and visually verified by the user: it displays a `cup.and.saucer` / `cup.and.saucer.fill` icon in the bar (plus remaining minutes when timed) and opens a Wi-Fi-style popover with a top tap-to-toggle status card and duration presets (`Indefinite`, `15 minutes`, `30 minutes`, `1 hour`, `2 hours`) backed by `caffeinate -di`.

## Codebase Understanding

## Architecture Overview

- OmniWM's shell exposes `ctx.state.awake` (`{ on: boolean, ["until"]: number? }`) as read-only state in `omniwm.d.luau`, with no built-in awake toggle action. Shell commands are executed via `omniwm.run(command)`.
- `~/.config/omniwm/shell/shell.toml` is symlinked to the dotfiles repo, while `~/.config/omniwm/shell/default/` and `~/.config/omniwm/shell/widgets/` are real directories managed by OmniWM (so full `stow omniwm` conflicts unless individual custom widgets are symlinked).
- Popovers use `look.panel(ctx, { w = look.width + 28, ui.column(rows) })` with `look.group(...)` for inner dark rounded cards and `look.glyph(...)` for SF Symbols.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `widgets/caffeinated/init.luau` | Custom keep-awake widget (`render` + `popout`) | Main deliverable created in this session |
| `shell.toml` | Active bar config (`profile = "default"`, `theme = "wallpaper"`, `scheme = "vibrant"`) | Added `"caffeinated"` to `trailing` before `"clock"` |
| `omniwm.d.luau` | Luau type definitions for OmniWM shell APIs | Verified `Awake`, `omniwm.run`, and `ui.*` primitives |
| `default/lib/wifi.luau` | Built-in Wi-Fi popover implementation | Reference for `look.group`, `look.glyph`, `grow = 1`, and numeric `look.width` |

### Key Patterns Discovered

- `ui.spacer{}` and `look.row{}` do not exist in OmniWM's UI runtime; calling them silently prevents `popout(ctx)` from opening. Use `ui.row{ ... }` with `grow = 1` on the left element to push right-aligned elements to the edge.
- `w = "fill"` is not reliable in `look.panel` / `look.group`; use numeric `width = look.width` and `w = width - 24` for inner rows (matching `default/lib/wifi.luau`).
- For bar glyphs, omitting `color` (i.e. `nil`) when inactive uses the theme's default bright foreground, matching `volume` and `wifi`; `"foreground/0.55"` renders too dim/greyish.

## Work Completed

### Tasks Finished

- [x] Verified no built-in caffeine widget exists in `default/widgets/` and `ctx.state.awake` is read-only.
- [x] Designed widget behavior via interactive grilling (display + system `caffeinate -di`, left-click popover, presets `15m`/`30m`/`1h`/`2h` + `Indefinite`).
- [x] Created `widgets/caffeinated/init.luau` and added `"caffeinated"` to `shell.toml`.
- [x] Symlinked `widgets/caffeinated` into `~/.config/omniwm/shell/widgets/caffeinated`.
- [x] Iterated on popover UI (`look.group` status card + presets card) and bar icon brightness until user confirmed.

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `widgets/caffeinated/init.luau` | Created widget with `render` and `popout` | Implements `caffeinate -di` control and OmniWM-native popover UI |
| `shell.toml` | Added `"caffeinated"` to `trailing` before `"clock"` | Places widget on the right side of the bar |

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Manage `caffeinate -di` via `omniwm.run` | Built-in `awake` action vs `caffeinate` CLI | `omniwm.d.luau` exposes `ctx.state.awake` read-only with no toggle action |
| Symlink `widgets/caffeinated` directly | `stow omniwm` vs single-widget `ln -s` | `stow` aborted on OmniWM-owned files in `~/.config/omniwm/shell/default/` and `widgets/` |
| Left-click popover with status card + presets | Direct toggle vs right-click menu vs popover | User selected popover with `Indefinite`, `15m`, `30m`, `1h`, `2h` |

## Pending Work

## Immediate Next Steps

1. Commit `widgets/caffeinated/init.luau` and `shell.toml` (and this handoff) to git when ready.
2. Optionally add a `settings.toml` inside `widgets/caffeinated/` if user wants configurable default presets or `-d`/`-i` flags exposed in OmniWM's GUI settings.

### Blockers/Open Questions

- None.

### Deferred Items

- Exposing `caffeinated` options in a `settings.toml` file (not needed unless user wants GUI-configurable presets).

## Context for Resuming Agent

## Important Context

- `~/.config/omniwm/shell/widgets/caffeinated` is a symlink to `/Users/rg8/dotfiles/omniwm/.config/omniwm/shell/widgets/caffeinated`. Edits in the workspace take effect after reloading the OmniWM shell.
- Local state (`localActive`, `localUntil`, `localPresetSeconds`) is kept in module scope alongside `ctx.state.awake` so the UI updates immediately on click without waiting for state polling.

## Assumptions Made

- `pkill -x caffeinate` is safe to terminate any prior `caffeinate` instance before starting a new one.

## Potential Gotchas

- `killall OmniWM && open -a OmniWM` can fail with `_LSOpenURLsWithCompletionHandler ... error -600` if `open` runs before the old process exits; use `killall OmniWM && sleep 1 && open -a OmniWM`.
- Do not use `ui.spacer{}` or `look.row{}` in OmniWM Luau widgets—neither exists and both break `popout(ctx)` silently.

## Environment State

### Tools/Services Used

- OmniWM.app (`/Applications/OmniWM.app`)
- macOS `/usr/bin/caffeinate`

### Active Processes

- OmniWM running; `caffeinate -di` only runs when toggled on via the widget.

### Environment Variables

- None required.

## Related Resources

- [widgets/caffeinated/init.luau](file:///Users/rg8/dotfiles/omniwm/.config/omniwm/shell/widgets/caffeinated/init.luau)
- [shell.toml](file:///Users/rg8/dotfiles/omniwm/.config/omniwm/shell/shell.toml)
- [omniwm.d.luau](file:///Users/rg8/dotfiles/omniwm/.config/omniwm/shell/omniwm.d.luau)

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
