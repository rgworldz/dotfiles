# Handoff: OmniWM 0.9.5 migration + Scene Tokyo Night theme port

## Session Metadata
- Created: 2026-12-14 12:40:52
- Project: /Users/rg8/dotfiles (package: omniwm/.config/omniwm)
- Branch: main
- Session duration: ~1h (2026-12-14 midday; file mtimes 12:07–12:41)

### Recent Commits (for context)
  - 4c74eb2 omniwm: agents harness widget with usage bars, media popout centered
  - 91ae616 omniwm: string onClick transport buttons, border width 6
  - 1bee103 omniwm: rebuild single visualizer, flat rounded bar, media-bar transport
  - 421701c omniwm: apple menu in floating bar, remove phantom top reservation
  - df4b545 omniwm: audio visualizer widget + docs prune/audit

## Handoff Chain

- **Continues from**: [2026-12-13-114832-omniwm-bar-visualizer.md](./2026-12-13-114832-omniwm-bar-visualizer.md)
  - Previous title: OmniWM bar layout + audio visualizer (single widget, flat rounded bar)
- **Supersedes**: `2026-12-13-114832-omniwm-bar-visualizer.md` for current bar state; that file is still the
  authority for *why* the bar looks the way it does (flat rounded pill, single AV strip, media-bar history,
  fullWidth/taper traps, CPU measurements, window-corner-radius dead end).

## Current State Summary

Two unrelated waves of work landed today, committed as `9abe844` on top of `4c74eb2`:

1. **Scene theme switch** (12:07): the desktop palette moved from Catppuccin Macchiato to **Tokyo Night
   1.0.0 (dark)**, and every Scene-managed consumer was regenerated — kitty `scene-theme.conf`, starship
   `[palettes.scene]`, yazi `init.lua`, `bordersrc`, and OmniWM `settings.toml` (borders + overview colours).
2. **OmniWM 0.9.0 → 0.9.5 upgrade migration** (12:22–12:41): brew updated the app; the managed default
   widgets changed, so all local overrides were patched. `omniwm.l10n` was **removed** — every call was
   replaced with plain strings / `string.format`. `workspaces` was **rebased onto the 0.9.5 managed file**
   (column groups, tight fallback, measured labels, capsule/scroll behaviour) with the jelly trail
   re-applied. The `clock` override was **deleted** (managed default caught up); `apple-menu` is **kept**
   with a comment explaining why the local copy must exist. The live `shell.luau` was hand-cleaned by the
   user (unused padding/`control-center`/`omniwm` items dropped, `agents` moved to trailing after
   `media-bar`).

Verified live at handoff time: `omniwmctl query shell-widgets` → profile `duskline`, `problems: []`, all
widgets `loaded`; `omniwm/scripts/check-docs.py` → all policies satisfied (3 md files, 145 LOC).

3. **Live bar tweaks** (12:47–13:00): the bar clock now renders 24 h through a `clockBar` hook in
   `omniwm/.config/omniwm/shell/lib/look.luau`, and the media transport buttons were narrowed twice (30/26 → 24/20).

## Architecture Overview

- OmniWM 0.9.5 shell: Luau widgets in `shell/widgets/<id>/`, shared libs in `shell/lib/`, profiles in
  `shell.luau` inside the shell dir. **The live config root is `~/.config/omniwm/`** (`~/.config/omniwm/shell/...`).
  The previous handoff's "live copy at ~/.config/omniwm/omniwm/.config/omniwm/shell/shell.luau" was wrong.
- The live shell dir is a **real copy**, not a stow symlink (symlinked shell dirs loop the file observer),
  and it carries live-only extras the repo does not track: `shell/{default,duskline,duskline-av,av-bottom,
  lake,nocturne,vitreus,wayline,themes,.backups}`. The repo snapshot only has `shell/{lib,widgets,shell.luau}`.
- `shell/default/` (managed defaults, replaced on app update) and `.backups/` are **gitignored**; the style
  folders and `themes/` are live-only by (long-standing, still undecided) convention.
- Scene is the desktop theme manager: `~/.config/scene/theme.json` is the source of truth. Consumers:
  kitty (managed include file), starship (`scene-update.sh` rewrites `[palettes.scene]` + yazi + OmniWM
  border + fish colours), borders (managed include block), yazi (`init.lua` literal palette), and OmniWM
  via `sync-border-theme.py` (launchd job `com.rg8.omniwm-border-sync`, loaded).
- Bar profile is `duskline`. Current live layout: leading `apple-menu, workspaces, scratchpads,
  audio-visualizer`; trailing `media-bar, agents, volume, wifi, battery-details, clock`; island disabled;
  one workspace bar, shrink-wrapped (`fullWidth = false`), width ~1123px.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| omniwm/.config/omniwm/shell/shell.luau | All profiles (duskline active) | **Stale vs live**: still lists `bar-pad`, `omniwm`, `control-center`, `bar-pad-end`; old `iconColor` |
| omniwm/.config/omniwm/shell/widgets/workspaces/init.luau | 0.9.5 managed workspaces + trail fork | Largest change today (column groups, tight fallback, measured labels) |
| omniwm/.config/omniwm/shell/widgets/workspaces/settings.luau | Adds `showColumnGroups` toggle | New key consumers can flip per profile |
| omniwm/.config/omniwm/shell/widgets/apple-menu/init.luau | Local Apple-logo override | Kept on purpose; comment explains managed-default zero-width behaviour |
| omniwm/.config/omniwm/shell/widgets/NOTES.md | Trap log | New "0.9.5 API changes (2026-12-14)" section is the canonical summary |
| omniwm/.config/omniwm/shell/widgets/clock/ (deleted) | Managed clock used instead | 0.9.5 default has meridiem + fixed reserve |
| omniwm/.config/omniwm/settings.toml | Tracked colour export (not read by the build) | Rewritten by `sync-border-theme.py` on theme switch |
| omniwm/.config/omniwm/sync-border-theme.py | Scene → OmniWM/shell palette sync | Runs from launchd on theme.json change |
| starship/.config/starship/scene-update.sh | Scene → starship/yazi/omniwm/fish rewrite | Also regenerates yazi palette + OmniWM accent |
| kitty/.config/kitty/scene-theme.conf | Scene-managed kitty colours | Rewritten on every theme switch, never hand-edit |
| yazi/.config/yazi/init.lua | yatline palette literals | Rewritten by `scene-update.sh` |
| borders/.config/borders/bordersrc | Managed include block | Same; width override dropped this session |
| aerospace/.config/aerospace/aerospace.toml | Window rules | New `com.google.Chrome` → workspace 2 rule |

Live-only (not in repo): `~/.config/omniwm/shell/themes/scene.luau` is what `theme = "scene"` loads, and the
style folders (`duskline/`, `wayline/`, …) hold their own look.luau forks.

## Key Patterns Discovered

- 0.9.5 removed `omniwm.l10n` (absent from `omniwm.d.luau`). Managed and local widgets use plain strings;
  formatted messages use `string.format("%s …", v)`. A missed call fails the widget with
  `attempt to call a nil value` at the first `l10n` line.
- Override policy after an upgrade: **diff each local fork against `shell/default/widgets/<id>`**
  (commands at the top of NOTES.md) and either rebase onto the managed file or delete the override when it
  has no remaining local delta (that is why `clock` went away).
- `apple-menu` must stay an override: the managed version returns a zero-width box unless
  `bar.style.hidesMenuBar` is true, which is false for inset/not-full-width bars even when the macOS menu
  bar is auto-hidden.
- 0.9.5 workspace mechanics: tight mode is now driven by the host (`bar.workspacesRoom` vs measured span)
  instead of a fixed width guess; Niri column groups render when `showColumnGroups`, not compact, and
  `ctx.data.barWindowLayout == true`; labels are measured via `ctx.format.measure` so pills size correctly;
  non-trail profiles set `pills.scroll = true`.
- New accessor in use: `ctx.select("bar", "style", "vertical")` (volume widget) instead of chaining
  `ctx.data.bar.style`.
- Scene palette is a single source: after any theme switch, re-run/inspect the consumers above. Do not
  hand-edit `scene-theme.conf`, `[palettes.scene]`, the yazi palette, the `bordersrc` include block, or
  `settings.toml` colours — they are regenerated.
- Docs budget in `omniwm/` is 250 tracked LOC (`omniwm/scripts/check-docs.py`); currently 145. NOTES.md is
  capped at 60 lines — the 0.9.5 section was written to fit.

## Tasks Finished

- [x] Upgraded OmniWM 0.9.0 → 0.9.5 (brew); restarted the app; backed up the live shell to
      `shell/.backups/pre-0.9.5-fix-20261214-122239`
- [x] Removed every `omniwm.l10n` call in local overrides (calendar lib, workspaces, volume, media-bar,
      now-playing component, media-island, audio-visualizer, agents) → plain strings / `string.format`
- [x] Rebased `workspaces` onto the 0.9.5 managed widget: column groups (`showColumnGroups`), host-driven
      tight fallback, measured label widths, capsule tray off/scroll fallback, trail re-applied
- [x] Deleted the `clock` override (repo + live); live bar now uses the managed default (meridiem + reserve)
- [x] Kept the `apple-menu` override with an explanatory header comment; still draws the Apple logo
- [x] Switched Scene theme Catppuccin → **Tokyo Night**, regenerated kitty/starship/yazi/borders/OmniWM colours
- [x] Cleaned live `shell.luau` bar: removed `bar-pad`, `bar-pad-end`, `control-center`, `omniwm` items;
      `agents` moved to trailing next to `media-bar`; `iconColor` = Tokyo Night muted `#a9b1d6ff`
- [x] Added aerospace rule: `com.google.Chrome` → workspace 2
- [x] Verified: widgets `problems: []` (all loaded, profile duskline), docs enforcer passes

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| omniwm/.config/omniwm/shell/widgets/workspaces/init.luau | Rebased on 0.9.5 managed file; column groups, tight fallback, measured labels, scroll fallback, `l10n` removed | Stay close to upstream; new upstream features wanted |
| omniwm/.config/omniwm/shell/widgets/workspaces/settings.luau | Added `showColumnGroups` (default false) | Expose Niri column-group borders |
| omniwm/.config/omniwm/shell/widgets/apple-menu/init.luau | `l10n` → string; header comment on managed-default zero width | Keep logo on inset bar |
| omniwm/.config/omniwm/shell/widgets/clock/{init,settings}.luau | Deleted | No local delta left in 0.9.5 |
| omniwm/.config/omniwm/shell/lib/calendar.luau | `l10n` → plain strings / `string.format` | API removed |
| omniwm/.config/omniwm/shell/widgets/{volume,media-bar,media-island,audio-visualizer,agents}/… + now-playing/component.luau | `l10n` → plain strings; volume uses `ctx.select` | API removed |
| omniwm/.config/omniwm/shell/widgets/NOTES.md | New "0.9.5 API changes" section; dropped stale `agents` note | Canonical upgrade traps |
| omniwm/.config/omniwm/settings.toml | Borders + overview colours → Tokyo Night accent `#7aa2f7` / bg tones | Regenerated by `sync-border-theme.py` |
| kitty/.config/kitty/scene-theme.conf | Catppuccin → Tokyo Night (Scene-managed file) | Theme switch |
| starship/.config/starship/starship.toml | `[palettes.scene]` → Tokyo Night | Rewritten by `scene-update.sh` |
| yazi/.config/yazi/init.lua | `scene` palette literals → Tokyo Night | Same |
| borders/.config/borders/bordersrc | Include block → `0xff7aa2f7` / `0xff414868`, width 3.0 dropped | Same |
| aerospace/.config/aerospace/aerospace.toml | Chrome → workspace 2 | User layout preference (pre-dates today) |
| yazi/.config/yazi/plugins | Submodule working tree dirty (26 plugin README deletions, at `1ef5fe0`) | Upstream plugin update, unrelated |
| omniwm/.config/omniwm/shell/shell.luau | **Not yet synced**: repo copy lacks the live cleanup hunk | Must be copied from live before commit |

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| l10n handling | Shim `omniwm.l10n` locally vs plain strings everywhere | API is gone from `omniwm.d.luau`; managed widgets already use plain strings — a shim would diverge |
| Workspaces override | Patch the old 0.9.0 fork vs rebase onto the 0.9.5 managed file | Rebase gets column groups/tight/measured labels and keeps future diffs small; trail re-applied on top |
| Clock override | Patch `l10n` vs delete | Managed 0.9.5 clock now matches (meridiem + reserve); deletion keeps override count down |
| Apple menu override | Delete vs keep | Managed default is zero-width unless `hidesMenuBar`; the override is load-bearing |
| Theme target | Re-tint the old purple Scene palette vs adopt Tokyo Night | User picked Tokyo Night; the whole desktop moves together |
| Repo/live drift | Overwrite repo with live vs leave for a deliberate sync | User edits live directly; sync stays a separate explicit step |

## Pending Work

## Immediate Next Steps

1. **Sync the last stale repo file.** `omniwm/.config/omniwm/shell/shell.luau` still lists `bar-pad`,
   `omniwm`, `control-center`, `bar-pad-end` and holds old `iconColor` / `backgroundOpacity` /
   missing `hideEmptyWorkspaces`; the live copy has moved on several times. Copy live → repo when the user
   stops editing, then commit. (Everything else, including `omniwm/.config/omniwm/shell/lib/look.luau` and media-bar, is committed.)
2. **Re-verify the 0.9.5 bar visually** (it is live and `problems: []`, but behaviour is unverified): trail
   animation on workspace switch, tight fallback on a narrow/inset bar, `showColumnGroups` on a Niri-column
   layout, and that the AU spectrum still draws (`taper = 1`, `fullWidth = false`).
3. Decide whether `shell/{duskline,duskline-av,av-bottom,lake,nocturne,vitreus,wayline,themes}/` should
   become tracked. Repo `shell.luau` says `theme = "scene"` but the live-only scene theme file is not
   tracked, so the repo snapshot cannot be deployed on its own.

### Blockers/Open Questions

- [ ] Repo vs live `shell.luau` divergence needs an explicit merge (step 1); do **not** assume the repo file
      is newer — the live one is.
- [ ] The `yazi/.config/yazi/plugins` submodule is dirty (26 deleted READMEs inside plugin dirs at
      `1ef5fe0`). Decide: commit the submodule bump or restore the READMEs.
- [ ] The theme port is a Scene-driven rewrite; if Scene goes back to Catppuccin, all of these files flip
      back automatically — do not "fix" them by hand.

### Deferred Items

- Blinded docs ablation: still skipped — docs are minimal (145/250 LOC) and enforcer-guarded.
- Host settings (`focus.followsMouse`, borders) for the <1% CPU goal: still the user's call (unchanged).
- Dormant profiles (`default`, `vitreus`, `lake`, `nocturne`, `wayline`) kept as alternates.

## Important Context

- **Live config root is `~/.config/omniwm/`** — `shell/`, `settings.luau`, `settings.toml`. The user edits
  these directly and often. The repo copy under `dotfiles/omniwm/.config/omniwm/` is a partial snapshot;
  treat live as truth and sync repo **from** live, never the reverse, without diffing first.
- Current active profile: `duskline`. `omniwmctl shell profile <name>` cycles apply `shell.luau` edits;
  widget `init.luau` edits reload live without a cycle.
- **The look in force is `omniwm/.config/omniwm/shell/lib/look.luau`** (a thin `require("./skin")` override; `skin.luau` is
  resolved from `shell/default/lib/`). Style folders such as `shell/duskline/` are NOT loaded: editing
  the duskline style's look file changed nothing even after a profile cycle (probed 2026-12-14 by forcing
  `base = 20` and a red clock text). Put bar-wide look changes in `omniwm/.config/omniwm/shell/lib/look.luau`, not the style.
- Clock: macOS delivers `data.clock` with a **U+202F narrow no-break space** before the meridian, so
  `gsub("%s*%a+$")` alone does not strip "PM" — normalise `\u{202F}` to a space first. The 24 h renderer is
  `clockBar` in `omniwm/.config/omniwm/shell/lib/look.luau` (managed widget calls `look.clockBar` when present).
- Live bar (verified via `omniwmctl query shell-widgets`/`displays`): leading `apple-menu, workspaces,
  scratchpads, audio-visualizer`; trailing `media-bar, agents, volume, wifi, battery-details, clock`; bar
  width ~1123px; island disabled.
- The `agents` widget is live: `poll.py --loop` running (pid 76944), JSON records in
  `~/.local/state/omniwm/agents/usage/*.json`, publishes the `agents_state` var. Do not start a second poller.
- `media-bar` is back in **trailing** (live), not leading as the previous handoff described.
- Everything today is uncommitted; `HEAD` is `4c74eb2`. The previous handoff file is already committed
  (in `91ae616`).

## Assumptions Made

- The `.backups/pre-0.9.5-fix-20261214-122239` snapshot is the pre-migration live shell and safe to consult
  (app-managed, gitignored).
- Scene regenerated `settings.toml` and the other palette files; their content was not hand-authored today.
- Uncommitted aerospace/yazi-submodule changes pre-date this session and were left untouched on purpose.
- `settings.toml` is a tracked export, not read by the running build (live settings live in `settings.luau`).

## Potential Gotchas

- A stray `omniwm.l10n(...)` call makes the whole widget `state: failed` with `attempt to call a nil value`
  — grep for `l10n` before testing.
- Style-folder look edits are a no-op in this setup (see Important Context); silent, no error is reported.
- `shell/default/` is app-managed and gitignored; re-diff forks against it after every OmniWM upgrade and
  re-read the "0.9.5 API changes" section of NOTES.md.
- Repo `shell.luau` currently references widgets that no longer exist in live (`bar-pad`, `bar-pad-end`,
  `control-center`, `omniwm`). Loading the repo file as-is would change the bar; sync first.
- Never hand-edit Scene-managed files — the next theme switch overwrites them.
- `wayline`/`duskline` look.luau forks were ported to the 0.9.5 API by hand; they are live-only and will
  drift silently if the managed 0.9.5 baseline changes again.
- Shrink-wrapped bar: any widget width change re-centres the bar (title slots / `reserve` still matter).
- `enabled` remains a reserved OmniWM option name; use `active`.

## Environment State

### Tools/Services Used

- OmniWM **0.9.5** (brew), app running (pid 46980, started ~12:07)
- `omniwmctl query shell-widgets|displays`, `shell profile|trigger|set|unset`, `command media-*`
- Scene app running; `~/.config/scene/theme.json` → `scene/tokyo-night` (dark)
- launchd agent `com.rg8.omniwm-border-sync` (loaded; runs `sync-border-theme.py` on theme change)
- `omniwm/scripts/check-docs.py` (docs budget 250 LOC, currently 145)

### Active Processes

- `OmniWM.app` (pid 46980), Scene app, `agents/poll.py --loop` (pid 76944)
- No leftover swift/osascript/launchd media-fallback helpers (that pipeline was deleted in the previous session)

### Environment Variables

- `TMPDIR` (used by the old fallback pipeline; no longer relevant)
- `SCENE_EVENT` (read by scene-update.sh when Scene invokes it)

## Related Resources

- `.claude/handoffs/2026-12-13-114832-omniwm-bar-visualizer.md` — bar geometry/history, AV traps, CPU data
- `omniwm/.config/omniwm/shell/widgets/NOTES.md` — trap log, 0.9.5 API changes, upstream-diff commands
- `omniwm/.config/omniwm/sync-border-theme.py` — Scene theme.json → OmniWM/shell palette
- `starship/.config/starship/scene-update.sh` — Scene → starship/yazi/omniwm/fish palette rewrite
- `omniwm/AGENTS.md` — router: verify commands and hard-won traps
- `/Users/rg8/.agents/skills/session-handoff/references/handoff-template.md` — template followed

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
