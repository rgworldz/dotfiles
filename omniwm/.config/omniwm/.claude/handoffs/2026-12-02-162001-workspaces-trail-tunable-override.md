# Handoff: Workspaces trail speed + durable shell override

## Session Metadata
- Created: 2026-12-02 16:20:01
- Project: /Users/rg8/dotfiles/omniwm/.config/omniwm
- Branch: main (dotfiles repo; the omniwm config is now tracked there)
- Session duration: ~45 minutes

### Recent Commits (for context)
  - c781948 omniwm: remove currency shell app
  - 5bd3bde omniwm: track config; fork workspaces widget with tunable jelly trail
  - be20c25 Sync from aetheria
  - 6aad377 Sync from aetheria
  - 8874ce5 Sync from aetheria

## Handoff Chain

- **Continues from**: [2026-12-02-152935-workspaces-jelly-trail.md](./2026-12-02-152935-workspaces-jelly-trail.md)
  - Previous title: Workspaces jelly trail animation
- **Supersedes**: None

## Current State Summary

Continued the custom jelly-trail animation from the previous handoff. The user wanted workspace switches to feel as fast as switching to an empty workspace, then iterated on timing (0.40s → 0.16s → 0.25s/0.15s) and finally chose a constant duration with a tunable speed multiplier. The widget was moved out of the managed `default/` folder into the top-level user override so app updates stop replacing it, the option was declared in both `settings.toml` (OmniWM 0.8.0) and `settings.luau` (current upstream), notes were added, and the config was committed to the dotfiles git repo. Separately, the broken `currency` shell app and its `Shift+Command+C` hotkey were removed. Everything requested is implemented and committed (`5bd3bde`, `c781948`); the only thing not done by the agent is a visual confirmation on the live bar (IPC is off, so `omniwmctl` cannot query diagnostics).

## Codebase Understanding

### Architecture Overview

OmniWM 0.8.0 is installed at `/Applications/OmniWM.app`. Its user config lives in `~/.config/omniwm/`: `settings.toml` for app settings and `shell/` for the editable Luau shell (OmniShell). The shell folder has:

- `shell/shell.toml` — the active profile (`profile = "default"`), bar lanes, per-widget settings.
- `shell/default/` — managed by OmniWM; bundled widgets, themes, shaders; replaced on each release. Edits there are not durable.
- `shell/widgets/` — top-level user overrides; take precedence over the selected profile (`ShellConfig.directories` resolves the shell root first).
- `shell/omniwm.d.luau` — shipped editor type definitions.

The Workspaces widget builds one pill per workspace and lays them out in a row/column. The jelly trail is drawn as a separate `ui.box` behind that row inside a `ui.stack`: `origin` frame on the old marker → animated stretch across the span → animated settle onto the destination marker. Focus changes are detected in `render` via `ctx.state.focus`; timers use `omniwm.after` and a token to cancel rapid switches.

Widget options are declared in the widget folder. OmniWM 0.8.0 reads `settings.toml`; current upstream (`main`) reads `settings.luau`. The declaration powers the Settings UI only — actual values arrive through the profile's `[profiles.default.widgets.workspaces]` table in `shell/shell.toml` (`trail = true`).

OmniWM divides shell animation durations by `general.animationSpeed` natively. The widget applies only its own multiplier, so effective trail duration is `0.20 / (trailSpeed × general.animationSpeed)`.

The host watches shell source/config files and reloads affected packages; restarting the app is normally unnecessary. IPC is disabled (`ipcEnabled = false` in `settings.toml`), so every `omniwmctl` command fails with `NSPOSIXErrorDomain Code=2`. Unified-log check used during the session returned no `shell`-category entries.

### Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `shell/widgets/workspaces/init.luau` | Active widget: pill layout + jelly trail | All trail logic and the `trailSpeed` lookup live here |
| `shell/widgets/workspaces/settings.toml` | Widget option declarations for OmniWM 0.8.0 (TOML) | Declares `trail` and `trailSpeed`; drives the Settings UI |
| `shell/widgets/workspaces/settings.luau` | Same options in current-upstream Luau format | Forward compatibility after an app update |
| `shell/widgets/NOTES.md` | Provenance + update-diff command | Read this first when maintaining the fork |
| `shell/shell.toml` | Active profile | `leading = ["apple-menu", "workspaces", "scratchpads"]`; `trail = true` under `[profiles.default.widgets.workspaces]` |
| `settings.toml` | OmniWM app settings | `general.animationSpeed = 1.0`, `ipcEnabled = false`, hotkey list; live-written by the Settings GUI |
| `/Users/rg8/dotfiles/.gitignore` | Repo ignore rules | Ignores `omniwm/.config/omniwm/shell/default/` and `.backups/` |
| `shell/default/widgets/workspaces/init.luau` | Managed widget (inactive) | Still contains the pre-override trail edits; replaced on update; ignored by git |

### Key Patterns Discovered

- Top-level `shell/widgets/<name>/` is a full replacement for the profile/default widget folder; it is not a partial patch.
- `Props.animate = { duration = seconds, curve = "easeInOut" }` is scaled by the app's `animationSpeed`; do not multiply global speed in Luau.
- The trail element must stay behind the workspace row; the rest bar is a marker-sized dot at the focused marker start, with opacity 1 for `indicator = "dots"` (covered by the focused pill).
- `omniwm.after` has a 0.01s minimum; phase advancement mutates `ctx.state` and triggers a re-render.
- Managed files are replaced on update; if edited, the updater preserves a copy as `<file>.edited-<date>` but the edited file is not active after the update.
- The dotfiles repo is dirty with many unrelated changes (including `node_modules` deletions); stage only explicit `omniwm/...` paths, never `git add -A`.

## Work Completed

### Tasks Finished

- [x] Lowered the trail from 0.40s adjacent to 0.16s, then retuned to 0.25s adjacent / 0.15s far at user request.
- [x] Replaced distance-scaled duration with a constant `0.20s` base.
- [x] Added a tunable `trailSpeed` multiplier (1×–4×, 0.25 step, default 1×) with clamping and NaN/missing fallback to 1×.
- [x] Declared the option in both `settings.toml` and `settings.luau`.
- [x] Copied the widget from `shell/default/widgets/workspaces` to `shell/widgets/workspaces` so updates no longer overwrite it.
- [x] Wrote `shell/widgets/NOTES.md` (fork provenance, speed formula, post-update diff command).
- [x] Added ignore rules for managed `shell/default/` and `.backups/` to the dotfiles repo.
- [x] Committed the tracked config and widget fork as `5bd3bde`.
- [x] Removed `apps/currency/` and the `Shift+Command+C` → `openShellApp.currency` hotkey; committed as `c781948`.
- [x] Deleted `shell/default/.backups/workspaces-20261202-143949/` after the user said to go ahead.

### Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `shell/widgets/workspaces/init.luau` | `TRAIL` now `{ base = 0.20, speed = 1, minSpeed = 1, maxSpeed = 4, stretch = 0.42, origin = 0.01, curve = "easeInOut" }`; `trailDuration(settings)` clamps `settings.trailSpeed`; `startTrail(state, from, to, total)`; render passes `trailDuration(settings)` | Constant, user-tunable trail speed; distance scaling removed |
| `shell/widgets/workspaces/settings.toml` | Added `[options.trailSpeed]` number option (default 1, min 1, max 4, step 0.25) | Make the speed tunable from Settings on 0.8.0 |
| `shell/widgets/workspaces/settings.luau` | New file; all five options in upstream Luau table format | Forward compatibility with upstream's option format |
| `shell/widgets/NOTES.md` | New file: fork origin, local changes, speed formula, update diff command | Makes maintenance and update review explicit |
| `shell/shell.toml` | Unchanged this session (`trail = true` already present) | Keeps the trail enabled |
| `/Users/rg8/dotfiles/.gitignore` | Added `omniwm/.config/omniwm/shell/default/`, `.../shell/.backups/`, `.../shell/**/.backups/` | Keep managed/generated files out of git |
| `settings.toml` | Removed the currency hotkey block; net also includes the user's GUI change `quakeTerminal.provider = "ghostty"` | Currency app removal; provider change was user-authored |
| `apps/currency/*` | Deleted `component.toml` and `init.luau` | App was not working |
| `shell/default/.backups/workspaces-20261202-143949/` | Deleted directory | Pre-trail backup no longer needed; override is git-tracked |

### Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Keep the custom origin→stretch→settle animation | Native `trail = true`, drop effect, custom | Native `trail` only lags one edge; cannot stretch then settle |
| Frozen top-level override as the long-term model | Patch after each update, upstream the trail, frozen override | Single-widget personal aesthetic; small manual merge cost |
| Diff the override after each OmniWM update | Check only major releases, ignore upstream | One diff catches API drift before the bar breaks |
| Constant duration instead of distance scaling | Distance-scaled, fixed, spring | Uniform speed across adjacent and distant switches |
| Tunable speed as a multiplier (1×–4×, 0.25 step) | Seconds, multiplier | User explicitly asked for a `1x`–`4x` control |
| Base 0.20s at 1×, default 1× | 0.25s base, default 1.5× | 0.20s was approved; default should match tuned feel |
| Keep `trail` boolean as master switch | Treat duration 0 as off | Avoids a special-case value |
| Declare option in both `settings.toml` and `settings.luau` | TOML only | Protects tunability across the option-format migration |
| Ignore managed `shell/default/` and `.backups/` in git | Track everything | Only the user layer needs history; managed files churn every release |
| One verified commit for the trail work | Multiple small commits | Clean checkpoint; user approved before commit |
| Leave the GUI-authored `provider = "ghostty"` change in `c781948` | Split into its own commit, revert | It is a legitimate user change; splitting was offered but not requested |

## Immediate Next Steps

1. Visual confirmation on the live bar: Settings → Styles & Widgets → Bar → Workspaces should show **Jelly trail speed**; 1× should feel like 0.20s; 4× should be visibly faster. The agent could not verify this (IPC off).
2. Confirm the converter app and `Shift+Command+C` are gone after OmniWM reloads/restarts; no `currency` references remain in the config.
3. Optional cleanup: split `provider = "ghostty"` out of commit `c781948` if the user wants tidy history.

### Blockers/Open Questions

- [ ] IPC is disabled, so `omniwmctl ping` fails and `query shell-widgets` cannot be used to confirm the effective widget source or option schema.
- [ ] The app's shell-category unified log was empty during the session; cannot confirm reload success from logs alone.
- [ ] User has not explicitly reported the final 1×/4× behavior; approval was implied by "Go ahead" (backup deletion).

### Deferred Items

- No upstream PR for the trail (personal config scope).
- No script/automation for post-update diffs; the command lives in `NOTES.md` (documentation only, per decision).
- `shell/default/widgets/workspaces/init.luau` still has the older trail edits (managed, ignored); harmless, replaced on update.
- The pre-trail backup was deleted; rollback now relies on git commit `5bd3bde` or the pristine widget inside the app bundle.

## Important Context

- The **active** Workspaces widget is `shell/widgets/workspaces/`, not `shell/default/widgets/workspaces/`.
- Duration formula: `0.20 / clamp(trailSpeed, 1, 4) / general.animationSpeed`. OmniWM applies `general.animationSpeed`; never apply it again in Luau.
- `settings.toml` is written live by OmniWM's Settings GUI. Check `git status`/`git diff` before committing; a user GUI change appeared mid-session (`provider = "ghostty"`).
- `omniwmctl` is installed at `/opt/homebrew/bin/omniwmctl` but IPC is off; commands fail. Do not assume a reload happened just because files were saved — ask the user or change `ipcEnabled` only with permission.
- The dotfiles repo has many unrelated staged/unstaged changes from before this session. Stage only `omniwm/.config/omniwm/...` paths.
- On an app update, `shell/default/` is replaced; the override remains. Run the diff from `NOTES.md` and port upstream changes manually.
- 0.8.0 reads widget options from `settings.toml`; current upstream reads `settings.luau`. Both files must stay in sync; 0.8.0 ignores the `.luau` one.
- The trail only starts when the focused workspace changes and the old/new cells have known geometry. Custom markers that hide `markerLength` disable it for that render (intentional).
- The removed currency app had a network capability (`open.er-api.com`); do not re-add it unless asked.

### Assumptions Made

- Installed OmniWM is 0.8.0 (`CFBundleShortVersionString`), and its bundled `ShellDefault` is pristine.
- `ctx.data.settings.trail` comes from `shell/shell.toml` (`trail = true`), not from the declaration default.
- Top-level widget overrides resolve before the profile folder in 0.8.0 (verified in `ShellConfig.directories` for v0.8.0).
- The host watches source files and reloads packages automatically.
- `math.clamp` and `tonumber` behave as standard Luau in the widget host.
- The user keeps the trail enabled and the workspaces widget in the leading lane.

### Potential Gotchas

- Do not edit managed `shell/default/` for durable changes; use `shell/widgets/`.
- `ui.stack` children paint in order; the trail must stay first (behind the row).
- `animate` attaches to changed geometry; the origin frame is a deliberate one-tick state.
- `omniwm.after` cancels must use the token; rapid switches reset to the last focused workspace by design.
- If the trail disappears after an update, first check that `settings.toml`/`settings.luau` option keys still match what `init.luau` reads, then diff against the new managed widget.
- The commit `c781948` mixes the currency removal with the user's provider change; splitting is optional but would require rewriting a local-only commit.
- The `.backups` folder is gone; do not look for it.

## Environment State

### Tools/Services Used

- `luau-compile` at `/private/var/folders/wn/8lqg3rm554s5vbx2fmm895zc0000gn/T/opencode/luau-compile` (temporary; may be cleaned by the OS).
- `python3` + `tomllib` for TOML validation.
- `git` in `/Users/rg8/dotfiles`; commits `5bd3bde`, `c781948`.
- `/usr/bin/log show --last 10m --predicate 'process == "OmniWM" AND category == "shell"'` for reload diagnostics (returned no entries).
- Docs: OmniWM website (profiles-palettes, development, input-motion, settings-reference).

### Active Processes

- OmniWM.app was running (pid 1368) at handoff time and watches the shell folder.
- No dev servers or background jobs from this session.

### Environment Variables

- None required.

## Related Resources

- Previous handoff: [2026-12-02-152935-workspaces-jelly-trail.md](./2026-12-02-152935-workspaces-jelly-trail.md)
- Local override notes: `shell/widgets/NOTES.md`
- Shell folder/profile rules: https://omniwm.app/omnishell/configuration/profiles-palettes/
- Development and reloads: https://omniwm.app/omnishell/configuration/development/
- Motion API (`animate`, `trail`): https://omniwm.app/omnishell/reference/input-motion/
- Settings reference (`animationSpeed`): https://omniwm.app/config/settings-reference/
- Upstream repo: https://github.com/OmniNull/OmniWM
- Pristine bundled shell: `/Applications/OmniWM.app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources/ShellDefault/`
