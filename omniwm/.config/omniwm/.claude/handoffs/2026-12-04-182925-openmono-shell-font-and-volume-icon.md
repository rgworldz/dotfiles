# Handoff: Plain OpenMono shell font + icon-only volume

## Session Metadata
- Created: 2026-12-04 18:29:25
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

- **Continues from**: [2026-12-02-215811-openmono-nerd-shell-font.md](./2026-12-02-215811-openmono-nerd-shell-font.md)
  - Previous title: OpenMono Nerd shell font
- **Supersedes**: [2026-12-02-215811-openmono-nerd-shell-font.md](./2026-12-02-215811-openmono-nerd-shell-font.md)
  - The old handoff described a managed `shell/default/lib/look.luau` edit and the Nerd family. OmniWM 0.9 replaced that file and the user chose plain OpenMono this time.

## Current State Summary

OmniShell now uses the plain **OpenMono** family for all `look.text` calls through a top-level library override at `shell/lib/look.luau`. Ten OpenMono faces are copied as regular `.ttf` files into `~/.config/omniwm/shell/fonts/`, OmniWM 0.9.0 (build 90) was restarted, and the shell log confirmed the override loads for every widget with no font-not-found or fallback warning. Separately, the volume bar item was forked into a top-level widget override that removes the percent text, leaving only the speaker/AirPods glyph; click/scroll and the popout are unchanged. Both changes are live and verified.

## Codebase Understanding

## Architecture Overview

OmniShell widgets draw labels through `look.text`, defined by `shell/default/lib/skin.luau` and customized by `look.luau`. `ui.text` accepts `font = "system"` or a family name loaded from the shell fonts folder.

In OmniWM 0.9, `require("../lib/<name>")` resolves from the top-level shell folder first, then the selected profile, then `default/`. This makes `shell/lib/look.luau` a supported library override. It shadows `shell/default/lib/look.luau` without touching a managed file. Top-level `shell/widgets/<name>/` overrides inherited widgets for every profile.

The live shell folder is a real directory. Some children are symlinks into `~/dotfiles/omniwm/.config/omniwm/` (`shell.toml`, `omniwm.d.luau`, `shell/widgets/NOTES.md`, widget override folders, and now `shell/lib/look.luau`). Fonts must stay real files in a real folder.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `shell/lib/look.luau` | Top-level library override; sets default font to `OpenMono` | The global shell font hook |
| `shell/default/lib/look.luau` | Managed stock skin entry | Source to diff after OmniWM updates |
| `shell/default/lib/skin.luau` | Stock look implementation; uses the passed `text` function | Do not edit |
| `shell/widgets/volume/init.luau` | Forked volume widget, icon only | Removes the percent text from the bar item |
| `shell/widgets/volume/settings.luau` | Volume widget options | Keeps `step` (scroll amount) |
| `shell/widgets/volume/settings.toml` | Older TOML options copy | Kept in sync with `settings.luau` |
| `shell/widgets/NOTES.md` | Override notes | Documents font and volume overrides |
| `~/.config/omniwm/shell/fonts/` | Live font files OmniWM loads | Contains 10 real OpenMono `.ttf` files, not tracked in git |
| `shell/default/.manifest.json` | Hashes of managed shell files | Defaults are unmodified, so hashes should match |

## Key Patterns Discovered

- Family name for plain OpenMono is exactly `OpenMono`. The previous family was `OpenMono Nerd`.
- `look.text` sets `font` only when the caller leaves it nil, so explicit per-widget fonts still win.
- Font files only load at startup; Luau source edits hot-reload.
- Unknown family names fall back to the system font and log once: `Widget <name>: font "<family>" was not found; using the system font`.
- OmniWM caps each fonts folder at 16 files of at most 16 MiB; the current folder has 10.
- A `require("./skin")` inside `shell/lib/look.luau` correctly falls back to `shell/default/lib/skin.luau`.

## Work Completed

## Tasks Finished

- [x] Added `shell/lib/look.luau` with `FONT = "OpenMono"` and the `look.text` hook
- [x] Copied 10 plain OpenMono faces into `~/.config/omniwm/shell/fonts/`
- [x] Symlinked the live override at `~/.config/omniwm/shell/lib/look.luau`
- [x] Restarted OmniWM and confirmed the new font files loaded
- [x] Verified the override loads for every widget via a temporary log line, then removed it
- [x] Forked the volume widget to show the glyph only, with no percent text
- [x] Symlinked `shell/widgets/volume` into the live config
- [x] Documented both overrides in `shell/widgets/NOTES.md`

## Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `shell/lib/look.luau` | New file; copies the 0.9 default `look.luau` and adds the `text` hook with `FONT = "OpenMono"` | Global font without editing a managed file |
| `shell/widgets/volume/init.luau` | New file; current default volume widget with the percent `look.text` block removed | Icon-only bar item |
| `shell/widgets/volume/settings.luau` | New file; same `step` option as the default | Override reads its own schema |
| `shell/widgets/volume/settings.toml` | New file; TOML copy of `step` | Keeps legacy format in sync |
| `shell/widgets/NOTES.md` | Added shell-font section and volume override notes | Explain maintenance and update diffs |
| `~/.config/omniwm/shell/fonts/OpenMono-*.ttf` | Replaced 4 Nerd faces, added 6 faces, 10 total | Plain OpenMono family across Regular/Light/Medium/SemiBold/Bold + italics |
| `~/.config/omniwm/shell/lib/look.luau` | Symlink to the dotfiles override | Live activation |
| `~/.config/omniwm/shell/widgets/volume` | Symlink to the dotfiles override | Live activation |

`settings.toml` and `shell/shell.toml` also show pre-existing local changes unrelated to this session. Do not revert them. The `node_modules` deletions in repo status are also unrelated.

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Plain OpenMono, not OpenMono Nerd | Nerd faces already in `shell/fonts`; plain family in `~/Library/Fonts` | User explicitly chose plain OpenMono |
| Top-level `shell/lib/look.luau` | Edit managed `shell/default/lib/look.luau` | 0.9 supports top-level library overrides; survives updates |
| 10 static faces | Only Regular/Bold; all weights | Medium/SemiBold labels were previously synthesized; include the real faces |
| Keep fonts out of git | Commit font bytes (`~12 MB`); symlink them | OmniWM rejects symlinks and paths outside the fonts folder |
| Volume as a widget override | Edit the managed volume widget | Managed files are replaced on update |

## Pending Work

## Immediate Next Steps

1. Ask the user to visually confirm the bar/clock/popouts look like plain OpenMono (log verification is done, visual confirmation is not).
2. On the next OmniWM update, diff the managed files against the overrides and port changes:
   ```sh
   diff -u "$HOME/.config/omniwm/shell/default/lib/look.luau" \
           "$HOME/.config/omniwm/shell/lib/look.luau"
   diff -u "$HOME/.config/omniwm/shell/default/widgets/volume/init.luau" \
           "$HOME/.config/omniwm/shell/widgets/volume/init.luau"
   ```
3. Commit the tracked overrides only if the user asks. Do not stage the unrelated `node_modules` deletions.

## Blockers/Open Questions

- [ ] Visual confirmation of plain OpenMono in the clock, calendar popup, and other labels.
- [ ] Should the keyboard-mode chip also use OpenMono? It calls `ui.text` directly and bypasses `look.text`.
- [ ] Should the 10 font files be added to the dotfiles repo as real bytes? A symlink will not work.

## Deferred Items

- `shell/default/lib/keyboard-mode.luau` draws its Paused/Prefix chip with `ui.text` directly, so it keeps the system font.
- `shell/default/widgets/effects-lab/init.luau` also calls `ui.text` directly.
- `omniwmctl` remains unusable because IPC is off.

## Context for Resuming Agent

## Important Context

The live shell is `/Users/rg8/.config/omniwm/shell`. It is a real directory; overrides are symlinked in from `/Users/rg8/dotfiles/omniwm/.config/omniwm/shell`. Do not stow a `shell/fonts` directory or symlink font files: OmniWM rejects non-regular files and files whose real path is outside the fonts folder.

OmniWM 0.9.0 replaced several managed files on 2026-12-04 and left `.edited-2026-12-04` symlinks pointing at stale copies under `dotfiles/.../shell/default/`. Treat `shell/default/` in the dotfiles tree as stale history, not the live source of truth. The live managed defaults are correct and unmodified by this session.

IPC is off (`ipcEnabled = false` in `settings.toml`), so `omniwmctl` fails with a transport error. Do not enable it without the user asking.

The shell log contains `Failed to start shell directory observation; retrying with periodic refreshes` since at least 17:15, before this session's changes. Periodic refresh still reloads source and configuration. It is not caused by the new symlinks.

Restarting OmniWM briefly drops the tiling session. The user has already had two restarts this session, one for the font files and one after converting `shell/lib` from a symlinked directory to a real directory containing a symlinked `look.luau`.

## Assumptions Made

- Absence of the not-found warning and the temporary `look override active: font=OpenMono` log confirm the family and override are active. This does not prove every weight maps to the intended OpenMono face, though real Medium and SemiBold files are installed.
- The user wants the bar volume item icon-only but still wants the popout and scroll behavior.
- The user chose plain OpenMono over OpenMono Nerd when asked.

## Potential Gotchas

- `look.text` only applies the default when `props.font == nil`. A widget that explicitly passes a font will not use OpenMono.
- The volume override has its own settings schema; if upstream changes the option set, copy it forward.
- The top-level `look.luau` duplicates the 0.9 `commandPalettePanel` customization. If upstream changes it, the override needs the new version.
- Editing `shell/lib/look.luau` hot-reloads. Adding or changing a `.ttf` requires a restart.
- Do not add `OpenMono-icons.ttf`; it has the same family style as Regular but contains icons instead of Latin text.
- Repo status is noisy with unrelated `node_modules` deletions. Leave those alone.

## Environment State

## Tools/Services Used

- OmniWM 0.9.0 (build 90), bundle `com.barut.OmniWM`, app `/Applications/OmniWM.app`
- Shell log: `/usr/bin/log show --last 10m --predicate 'process == "OmniWM" AND category == "shell"'`
- GNU Stow package `omniwm`; the shell's live children are manual symlinks
- Font sources: `~/Library/Fonts/OpenMono-*.ttf` (plain family, version 1.001, build 2026-11-27)

## Active Processes

- OmniWM is running as pid 4755 at handoff time. The pid may change if the user relaunches it.
- No dev server. The shell source watcher reloads Luau; font files need a restart.

## Environment Variables

- None specific to this task.

## Related Resources

- https://omniwm.app/omnishell/configuration/profiles-palettes/
- https://omniwm.app/omnishell/configuration/development/
- https://omniwm.app/omnishell/reference/ui-elements/
- `.claude/handoffs/2026-12-02-215811-openmono-nerd-shell-font.md` — previous font attempt
- `shell/widgets/NOTES.md` — override maintenance notes

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
