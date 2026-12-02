# Handoff: Workspaces jelly trail animation

## Session Metadata
- Created: 2026-12-02 15:29:35
- Project: `/Users/rg8/dotfiles/omniwm/.config/omniwm`
- Branch: `main` (the OmniWM config folder itself is untracked in the parent dotfiles repo)
- Session duration: Approximately 50 minutes

### Recent Commits (for context)
  - be20c25 Sync from aetheria
  - 6aad377 Sync from aetheria
  - 8874ce5 Sync from aetheria
  - 2f58e19 Sync from aetheria
  - 42205d1 Sync from aetheria

## Handoff Chain

- **Continues from**: None — this is a new, standalone task.
  - The existing [2026-11-30-200221-omniwm-widget-spacing.md](./2026-11-30-200221-omniwm-widget-spacing.md) covers unrelated clock/Apple-menu spacing work. Read it only if bar spacing questions come up.
- **Supersedes**: None

## Current State Summary

Implemented a kitty `cursor_trail`-style “jelly stretch” animation for the focused workspace marker in the OmniWM workspaces widget. The active workspace already renders as an elongated accent capsule; the new trail is a solid accent capsule that starts on the previously focused workspace’s dot, stretches across to the newly focused pill, then settles onto it. The code is written, compiles with `luau-compile`, and was exercised with a mock harness covering initial load, adjacent switch, rapid switch, disabled trail, and vertical layout. It has **not** been visually verified on the live bar because the `omniwm` CLI is not on `PATH`. The next action is for the user to reload the shell and inspect the animation.

## Architecture Overview

OmniShell is OmniWM’s editable Luau desktop shell. Bar widgets live in `shell/default/widgets/<name>/init.luau`; each widget exports `render(ctx)` (and optionally `popout(ctx)`). The host supplies desktop data through `ctx.data`, per-widget persisted-in-memory state through `ctx.state`, and the native `ui.*` element DSL plus `omniwm.*` services.

The workspaces widget builds one “pill” per workspace, then lays the pills out in a `ui.row` (horizontal) or `ui.column` (vertical). The focused workspace’s marker is an accent capsule (`dot * 2.6` wide); non-focused occupied workspaces use a gray dot; empty ones use an outlined ring. The widget’s profile options are declared in its `settings.toml` and supplied via `ctx.data.settings`.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `shell/default/widgets/workspaces/init.luau` | Main widget; pill layout, marker rendering, trail animation | All trail logic lives here |
| `shell/default/widgets/workspaces/settings.toml` | Declares widget options (`indicator`, `compact`, `occupiedBackground`, `trail`) | New `trail` boolean option, default `false` |
| `shell/shell.toml` | Active shell profile and widget ordering | `trail = true` under `[profiles.default.widgets.workspaces]` |
| `shell/default/.backups/workspaces-20261202-143949/` | Pre-change backup of `init.luau` and `settings.toml` | Restore point if the animation needs to be reverted |
| `shell/omniwm.d.luau` | Shipped Luau API declarations | `Props`, `Animate`, `Context`, `ServiceHandle` |
| `shell/default/lib/skin.luau` | Shared `look.*` helpers and capsule behavior | Marker/pill styling conventions |
| `shell/default/widgets/focus-ribbon/init.luau` | Shipped reference for `ctx.state` + `omniwm.after` from render | Proves render-time timers are supported in practice |
| `/Applications/OmniWM.app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources/ShellDefault/` | Upstream copy of the default shell | Compare against shipped source; `focus-ribbon` there also calls `omniwm.after` from render |

## Key Patterns Discovered

- Pills are laid out by the host row/column, but the trail needs absolute geometry, so the widget computes cell starts itself from each pill’s `length` plus `pills.gap` and `pills.pad`.
- The marker is always the second child of a pill (after the leading `edge` spacer), so `markerStart = edge + pill.gap`. Icons/separators come after the marker.
- `ui.stack` children are painted in array order (first behind, last on top). The trail is the first child, the workspace row is the second.
- `align = "topLeading"` plus `dx`/`dy` places the trail; `dx`/`dy` are paint offsets, not layout offsets.
- Rows/columns center children across the cross axis by default (`center = true`), so `dy = (crossSize - barCross) / 2` aligns the trail with the marker.
- `animate = { duration = ..., curve = "easeInOut" }` animates changed geometry. `ui.stack`/`ui.box` accept `Props` (including `fill`, `opacity`, `radius`, `decorative`).
- `omniwm.after(seconds, callback)` has a minimum delay of `0.01s`, returns a `ServiceHandle` with `cancel()`, and the callback can mutate `ctx.state` to drive another render.
- `ctx.state` mutations during `render` and in `after` callbacks are the established pattern for transient UI state (see `focus-ribbon`).

## Tasks Finished

- [x] Backed up the widget and its settings before editing.
- [x] Added a `trail` boolean widget option (default `false`) and enabled it in the user’s profile.
- [x] Added trail geometry helpers (`layoutCells`, `cellRect`, `trailSpan`, `trailBar`).
- [x] Extended each pill’s return cell with `markerStart`, `markerLength`, `markerCross`.
- [x] Added focus-change detection using `ctx.state.focus`; skips initial load, same-workspace updates, and unknown origins/destinations.
- [x] Implemented `origin` → `stretch` → `settle` phases with distance-scaled duration and timer-token cancellation.
- [x] Rendered the trail behind the workspace row and wrapped the widget in a `ui.stack` only when the trail is enabled and layout is fully known.
- [x] Verified the file compiles and exercised the phase logic with a mock harness.

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `shell/default/widgets/workspaces/init.luau` | Added `TRAIL` constants, `trailDuration`, `stopTrail`, `startTrail`, `layoutCells`, `cellRect`, `trailSpan`, `trailBar`; extended `workspacePill` cell metadata; wired focus detection and the stack wrapper into `render` | Implement the animation natively without new shaders/manifest entries |
| `shell/default/widgets/workspaces/settings.toml` | Added `[options.trail]` boolean, title “Jelly trail when switching workspaces”, default `false` | Make the effect opt-in |
| `shell/shell.toml` | Added `trail = true` under `[profiles.default.widgets.workspaces]` | Enable it for this user’s profile |

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Jelly stretch + settle, not fading ghost copies | Ghost trail, shader trail, native `trail` prop | User wanted a solid accent capsule matching the active pill; ghosts would read as translucent |
| Two phases, 42% stretch / 58% settle, `easeInOut` | Spring, overshoot, single phase | Settled through Q&A with the user |
| Duration scales with distance, floor `0.16s` | Fixed duration, spring | Adjacent switches get the full `0.40s`; long jumps stay snappy |
| Always render the trail bar; hide it at rest | Conditional insertion | Keeps the same keyed element so geometry can animate from the previous rest position |
| Rest geometry = dot-sized at the focused marker start | Rest = full focused pill | The first animated frame then starts exactly on the old dot instead of the old long pill |
| `origin` frame (one 10ms tick) before stretch | Animate opacity with the stretch | Prevents opacity from fading in when `animate` is attached |
| Opacity 1 at rest for `dots` when no custom marker | Opacity 0 for all indicators | The rest dot is fully covered by the focused accent pill; avoids any chance of a fade-in for the user’s actual config |
| Skip trail if any cell length is unknown | Best-effort geometry | Custom markers/labels can make lengths unknown; graceful fallback |
| Rapid switches cancel the in-flight timer and restart from the last focused workspace | Continue from current position | Explicit user requirement |

## Immediate Next Steps

1. Ask the user to reload the OmniShell (the `omniwm` CLI is not on `PATH`; the user must reload from the app or Settings).
2. Visually verify: adjacent switch, long jump, rapid switching, vertical bar, and `trail = false`.
3. If the trail does not animate (bar appears instantly or stays at rest), first confirm that `omniwm.after` callbacks trigger a re-render in this widget context. The shipped `focus-ribbon` relies on the same behavior, so it should; if not, move phase advancement into a render-driven clock instead.

## Blockers/Open Questions

- [ ] User has not yet visually verified the animation.
- [ ] `omniwm` CLI is not on `PATH`, so the agent cannot reload the shell or inspect the live bar.
- [ ] Effective bar config is slightly ambiguous: `shell/shell.toml` sets `showItemBackgrounds = false`, `transparentBackground = true`, `height = 38`; the widget’s own settings file has different defaults. The profile is assumed to win.
- [ ] The trail has only been verified with a mock harness, not on the native renderer.

## Deferred Items

- No docs, tests, or upstream polish (personal config scope).
- No native `trail = true` prop was added to the trail bar; it could add extra trailing-edge lag, but the two-phase timing already covers the design.
- No attempt to animate other indicators beyond dots/short-label pills; they fall back to no trail or a transparent rest element.

## Important Context

The animation is intentionally implemented entirely in `shell/default/widgets/workspaces/init.luau` with native `ui.box` + `animate`. Do **not** add a `.metal` shader or change the widget manifest.

Key mechanics:

- `layoutCells` assigns `cell.start` from each pill’s `length`, `pills.gap`, and `pills.pad`. It returns the total width/height or `nil` if any length is unknown.
- `cellRect` converts a cell to an absolute marker rect: `start = cell.start + cell.markerStart`, `length = cell.markerLength`, `cross = cell.markerCross or m.icon`.
- `trailSpan` finds the from/to cells by workspace id and returns a span from the earlier marker’s start to the later marker’s end, plus `distance` (index delta).
- `trailDuration` returns `0.40s` for adjacent moves, interpolates down to `0.10s`, and floors at `0.16s`.
- `startTrail` increments `state.trailToken`, cancels the previous timer, and schedules `origin` (0.01s) → `stretch` → `settle` → clear.
- `trailBar` draws:
  - `origin`: the from workspace’s dot, opacity 1, no animate.
  - `stretch`: the full span, opacity 1, `animate` over `stretch`.
  - `settle`: the destination pill rect, opacity 1, `animate` over `settle`.
  - rest: a dot at the focused marker start, opacity `1` for `dots` (covered by the pill) or `0` otherwise.
- The bar is `decorative = true` so it does not claim pointer input.
- `render` computes `total`, updates `ctx.state.focus`, starts a trail only when `settings.trail == true and total and previous and current and previous ~= current`, then wraps the row in `ui.stack{ key = "workspaces", trail, node }` with explicit `w`/`h`.

## Assumptions Made

- The active pill fully covers the rest trail dot for `indicator = "dots"`: same fill, radius, height, and left-aligned start.
- Row/column children are vertically/horizontally centered by default, so the trail’s cross-axis offset is `(crossSize - barCross) / 2`.
- `style.height` is the bar’s cross-axis thickness even when vertical, so `metrics`’ `across` calculation remains valid.
- `omniwm.after` callbacks cause the widget to re-render (supported by the shipped `focus-ribbon`).
- The user’s profile uses `indicator = "dots"`, `showLabels = true`, and a horizontal bar.

## Potential Gotchas

- If a workspace has no marker (e.g., `style.labels = false` with app icons present), `markerLength` is `nil` and no trail is drawn. This is intentional.
- `look.workspaceMarker` forces the rest opacity to `0` because a custom marker may not cover the dot.
- `total` being `nil` disables the trail for that render; the stack wrapper is also skipped, so the widget returns the plain row.
- Rapid switches deliberately snap the trail back to the last focused workspace’s dot before stretching again. This is per the user’s requirement, not a bug.
- Timers have a `0.01s` minimum; the origin phase is one tick, not a full animation frame.
- The trail is behind the row, so gray dots and app icons remain visible on top of it. Do not move it after the row.
- The OmniWM config folder is untracked in the parent dotfiles repo; `git status` shows `?? omniwm/.config/omniwm/`. Do not clean or commit unrelated changes.

## Tools/Services Used

- `luau-compile` / `luau-analyze` (downloaded temporarily to `/private/var/folders/wn/8lqg3rm554s5vbx2fmm895zc0000gn/T/opencode/`) for syntax and harness checks. Not installed system-wide.
- Mock harness at `/private/var/folders/wn/8lqg3rm554s5vbx2fmm895zc0000gn/T/opencode/trail_test.luau` (disposable; may be cleaned by the OS).
- `python3` + `tomllib` to validate the TOML files.

## Active Processes

- None.

## Environment Variables

- None required for this task.

## Related Resources

- OmniShell layout and styling: https://omniwm.app/omnishell/reference/layout-styling/
- OmniShell input and motion (`animate`, `trail`, springs): https://omniwm.app/omnishell/reference/input-motion/
- OmniShell async services (`omniwm.after`): https://omniwm.app/omnishell/reference/services/
- Upstream default shell: `/Applications/OmniWM.app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources/ShellDefault/`
- Pre-change backup: `shell/default/.backups/workspaces-20261202-143949/`
- Previous unrelated handoff: `.claude/handoffs/2026-11-30-200221-omniwm-widget-spacing.md`
