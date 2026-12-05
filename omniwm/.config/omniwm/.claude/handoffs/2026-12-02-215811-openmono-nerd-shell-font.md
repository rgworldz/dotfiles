# Handoff: OpenMono Nerd shell font

> **Superseded** by [2026-12-04-182925-openmono-shell-font-and-volume-icon.md](./2026-12-04-182925-openmono-shell-font-and-volume-icon.md). OmniWM 0.9 replaced the managed `look.luau` edit; the shell now uses plain OpenMono through a top-level library override.

## Session Metadata
- Created: 2026-12-02 21:58:11
- Project: /Users/rg8/dotfiles/omniwm/.config/omniwm
- Branch: main
- Session duration: ~30 minutes

### Recent Commits (for context)
  - 4f30f72 omniwm: add handoff for workspaces trail override
  - c781948 omniwm: remove currency shell app
  - 5bd3bde omniwm: track config; fork workspaces widget with tunable jelly trail
  - be20c25 Sync from aetheria
  - 6aad377 Sync from aetheria

## Handoff Chain

- **Continues from**: [2026-12-02-162001-workspaces-trail-tunable-override.md](./2026-12-02-162001-workspaces-trail-tunable-override.md)
  - Previous title: Workspaces trail speed + durable shell override
  - Different task. Read it only if the workspaces widget is in scope. Do not revert the trail.
- **Supersedes**: None

## Current State Summary

OmniShell text is set to the installed family **OpenMono Nerd**. The first edit only changed `look.text` and the clock stayed on the system font. OmniWM ignores fonts that are merely installed in `~/Library/Fonts`. The four text faces now sit as regular files in `~/.config/omniwm/shell/fonts/`, OmniWM was restarted, and the new process loaded the clock widget without the previous `font "OpenMono Nerd" was not found` warning. The user has not confirmed the clock or calendar popup by eye since that restart.

## Codebase Understanding

## Architecture Overview

OmniShell widgets draw labels through `look.text`, defined in `shell/default/lib/skin.luau` and replaced by `shell/default/lib/look.luau`. `ui.text` `font` is `"system"` or a family name loaded from the shell fonts folder. Unknown names log once and fall back to the system font. SF Symbols (`look.glyph` / `ui.symbol`) are not text fonts and were left alone.

The clock bar and its popup both go through `look.text`. `shell/default/widgets/clock/init.luau` `render` builds the bar label; `popout` returns `calendar.popout`, and `shell/default/lib/calendar.luau` uses `look.text` for the month, days, and events.

`shell/default/` is OmniWM-managed. `shell/widgets/<name>/` overrides a widget for every profile. Profile is `default` in `shell/shell.toml`. IPC is off (`ipcEnabled = false` in `settings.toml`), so `omniwmctl` fails.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `shell/default/lib/look.luau` | User skin entry. Sets default `font` on `look.text` | The global shell font |
| `shell/default/lib/skin.luau` | Stock `look.text`; uses a passed `text` function when present | Do not edit; `look.luau` already overrides it |
| `shell/default/widgets/clock/init.luau` | Bar clock | Uses `look.text`; no per-widget font |
| `shell/default/lib/calendar.luau` | Clock popup | Uses `look.text` |
| `shell/widgets/workspaces/init.luau` | Forked workspaces widget | Explicit wrong font name removed so it inherits `look.text` |
| `~/.config/omniwm/shell/fonts/` | Live font files OmniWM actually loads | Not in the dotfiles package |
| `shell/default/.manifest.json` | Hashes of stock shell files | look.luau hash no longer matches |

### Key Patterns Discovered

- `font` must be the Core Text family name. Installed family is `OpenMono Nerd`, not `OpenMono Nerd Font`. PostScript names are `OpenMonoNerd-Regular` and `OpenMonoNerd-Bold`.
- Docs: https://omniwm.app/omnishell/reference/ui-elements/ — family must come from `~/.config/omniwm/shell/fonts/` (every profile) or `<profile>/fonts/`. At most 16 `.ttf`/`.otf` files, each at most 16 MiB. A changed font file loads only after OmniWM restarts.
- Binary strings in OmniWM 0.8.0 (build 89): `Failed to load the style font`, `its family name is invalid`, `it could not be read`, `it is outside its fonts folder`, `it is not a regular file`, `it is larger than 16 MiB`.
- Shell logs: `/usr/bin/log show --last 10m --predicate 'process == "OmniWM" AND category == "shell"'`. Fallback line is `Widget clock: font "OpenMono Nerd" was not found; using the system font`.
- `look.luau` source edits reload without a restart. Font files do not.

## Work Completed

### Tasks Finished

- [x] Default shell text font set to `OpenMono Nerd` in `look.luau`
- [x] Removed six `font = "OpenMono Nerd Font"` overrides from the workspaces widget so they inherit that default
- [x] Diagnosed the clock staying on the system font from the shell log
- [x] Copied the four text faces into the live fonts folder and restarted OmniWM
- [x] Confirmed the new process loaded `clock` without the not-found warning (2026-12-02 21:42:35, pid 29020)

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `shell/default/lib/look.luau` | Passes a `text` function that sets `font = "OpenMono Nerd"` when `props.font` is nil, and keeps the secondary-color behavior from `skin.luau` | One default for every `look.text` call, including clock and calendar popup |
| `shell/widgets/workspaces/init.luau` | Deleted `font = "OpenMono Nerd Font"` from six `look.text` calls | That family does not exist, so those labels fell back to the system font and would have overridden the new default |
| `~/.config/omniwm/shell/fonts/OpenMono-Regular.ttf` | Copied from `~/Library/Fonts` | Text face. Regular file, not a symlink |
| `~/.config/omniwm/shell/fonts/OpenMono-Bold.ttf` | Copied from `~/Library/Fonts` | Bold / semibold weights |
| `~/.config/omniwm/shell/fonts/OpenMono-Italic.ttf` | Copied from `~/Library/Fonts` | Italic face |
| `~/.config/omniwm/shell/fonts/OpenMono-BoldItalic.ttf` | Copied from `~/Library/Fonts` | Bold italic face |

Git status for this repo is noisy with unrelated `node_modules` deletions and other package edits. Do not stage or clean those. This session's OmniWM source edits are only the two `.luau` files above. The font binaries are outside the git tree.

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Family name `OpenMono Nerd` | `OpenMono Nerd Font`, PostScript `OpenMonoNerd-Regular` | Core Text family of the installed faces is `OpenMono Nerd`. OmniWM's `font` property takes that family name |
| Default in `look.luau` | Edit every widget, edit managed `skin.luau` | `skin` uses a passed `text` function. `look.luau` is the existing skin hook |
| Real files in `~/.config/omniwm/shell/fonts/` | Stow symlink from the dotfiles package, symlink each `.ttf` | OmniWM rejects files that are not regular files and files whose real path is outside the fonts folder. A stow link was tried, the clock still logged not-found, then the symlink and the package `shell/fonts/` copies were removed |
| Omit `OpenMono-icons.ttf` | Include it with the text faces | Same family and style as Regular (`OpenMonoNerd-Regular`) but icon-only (no Latin). OmniWM keeps the first file loaded for a family, which could blank labels |
| Restart OmniWM twice | Wait for the file watcher | Docs and the binary say font files apply after restart. The first restart still used the symlink and failed. The second, after real files were in place, did not log the fallback |

## Pending Work

## Immediate Next Steps

1. Ask the user to look at the bar clock and open its popup. The log says the family loaded; the user has not confirmed it looks like OpenMono Nerd.
2. If it still looks like the system font, check the shell log again for `was not found` or `Failed to load the style font` after the latest pid.
3. If the family loads but medium/semibold labels look wrong, the static faces are only Regular and Bold. `look.text` still passes `weight = "medium"` and `"semibold"`.

### Blockers/Open Questions

- [ ] Visual confirmation of the clock and popup is still open. Needs the user to look.
- [ ] Question: should `~/.config/omniwm/shell/fonts/*.ttf` be copied into the dotfiles repo as real bytes (about 4.4 MB) so a future `stow` does not depend on `~/Library/Fonts`? A symlink will not work. Do not `stow` a `shell/fonts` directory onto `~/.config/omniwm/shell/fonts` or OmniWM will reject it again.

### Deferred Items

- Keyboard-mode chip in `shell/default/lib/keyboard-mode.luau` calls `ui.text` directly, so it does not inherit `look.text`. Left alone; it is not the clock.
- `shell/default/widgets/effects-lab/init.luau` also calls `ui.text` directly.
- No commit was requested.

## Context for Resuming Agent

## Important Context

The clock failed to change because the font was not in OmniWM's shell fonts folder, not because `look.luau` was ignored. At 21:28 the shell log was `Widget clock: font "OpenMono Nerd" was not found; using the system font`. After copying regular `.ttf` files into `~/.config/omniwm/shell/fonts/` and restarting, pid 29020 at 21:42:35 logged `Loaded widget clock` and did not log that warning.

`~/Library/Fonts` still has the originals, including `OpenMono-icons.ttf` (2.0 MB, icon-only, same family). Do not add that file to `shell/fonts/`.

`look.luau` is a managed file. Its manifest hash in `shell/default/.manifest.json` for `shell/default/lib/look.luau` was `3d44fec9f18eff4539c598c4c976d452bbd0be07ac84aed0b1c464187ed4b9e7` before this edit. An OmniWM update keeps a modified managed file beside the new copy as `.edited-<name>`. Do not revert `look.luau` to the stock one-line `return require("./skin")({ capsules = true })` or the font default disappears.

The workspaces override must not grow a `font = "OpenMono Nerd Font"` line again. That string is not an installed family.

OmniWM was quit and reopened with `osascript -e 'quit app "OmniWM"'` and `open -a OmniWM`. IPC stays off. Do not flip `ipcEnabled` without the user asking.

## Assumptions Made

- Absence of the not-found log on pid 29020 means the family resolved. It does not prove every weight maps to OpenMono rather than a synthesized system face.
- Clock popup text all flows through `look.text` in `calendar.luau`. No separate popup font was found.
- The user wants the whole shell, not only the clock. The clock was the surface they noticed still unchanged.

## Potential Gotchas

- `stow -d ~/dotfiles -t ~ omniwm` will recreate `~/.config/omniwm/shell/fonts` as a symlink if `shell/fonts/` is added back under the package. That breaks font loading. The package directory was removed on purpose.
- `~/.config/omniwm/shell` is a real directory. Some children (`shell.toml`, `look.luau`, `omniwm.d.luau`) are symlinks into `~/dotfiles/omniwm/.config/omniwm/`. `shell/fonts` must stay a real directory of regular files.
- Editing `shell/default/**` changes the manifest hash. Widget overrides belong in `shell/widgets/`. The font hook is `look.luau` because there is no top-level skin override.
- Repo git status includes a large unrelated `node_modules` deletion and other package edits. Leave them alone.
- Quitting OmniWM drops the current tiling session briefly. Do not restart it again unless font files change.

## Environment State

### Tools/Services Used

- OmniWM 0.8.0 (build 89), bundle `com.barut.OmniWM`, app `/Applications/OmniWM.app`
- Shell log category `com.barut.OmniWM:shell`
- GNU Stow package `omniwm` from `~/dotfiles`. Fonts were not left stowed
- Font sources: `~/Library/Fonts/OpenMono-*.ttf` (family `OpenMono Nerd`, version 1.001, build 2026-11-27)

### Active Processes

- OmniWM was restarted at 21:42 and was running as pid 29020 when the successful clock load was logged. The pid may have changed if the user relaunched it later.
- No dev server. The shell file watcher reloads Luau. It does not pick up new font files.

### Environment Variables

- None specific to this task

## Related Resources

- https://omniwm.app/omnishell/reference/ui-elements/
- https://omniwm.app/omnishell/configuration/development/
- https://omniwm.app/omnishell/configuration/profiles-palettes/
- Previous handoff: `.claude/handoffs/2026-12-02-162001-workspaces-trail-tunable-override.md`
- `shell/widgets/NOTES.md` describes the workspaces fork and how to diff it against `shell/default/widgets/workspaces/init.luau`

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
