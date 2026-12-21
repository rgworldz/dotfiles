# Handoff: OmniWM 0.9.6 upgrade, bar cleanup, and commit sweep

## Session Metadata
- Created: 2026-12-21 09:51:26
- Project: /Users/rg8/dotfiles
- Branch: main
- Session duration: Single session (upgrade + bar cleanup + 5 commits + push)

### Recent Commits (for context)
  - 0f50737 snapshots: oh-my-posh switch backup (2026-12-20)
  - fcf46cd omniwm: stop tracking .sakana session logs
  - 11b86c5 omniwm: stop tracking .sakana session logs
  - 2d5565c omniwm: track OMP in agents widget
  - c95e20e omniwm: drop bar-pad, omniwm and control-center from duskline

## Handoff Chain

- **Continues from**: None (fresh start)
- **Supersedes**: None

> This is the first handoff for this task.

## Current State Summary

OmniWM was upgraded 0.9.5 → 0.9.6 via Homebrew Cask; nothing broke.
All custom widgets load clean. The active `duskline` bar profile was
cleaned up in `shell.luau` (removed `bar-pad`, `bar-pad-end`, the
`omniwm` button menu, and `control-center`) — GUI settings edits alone
do not survive a shell reload, because `shell.luau` is the source of
truth. All session work is committed and pushed to `origin/main` at
`0f50737`; the only remaining worktree dirt is the pre-existing
uncommitted state inside the `yazi/.config/yazi/plugins` submodule,
which cannot be committed from this repo (no `.gitmodules` entry).
No pending edits. Next work is optional: optionally rebasing the
`workspaces` fork onto 0.9.6 (only missing the new `hideInactiveIcons`
option) and/or deciding what to do about the yazi submodule dirt.

## Codebase Understanding

### Architecture Overview

Stow monorepo: `omniwm/.config/omniwm/` is the tracked source for
`~/.config/omniwm/`. The shell is **copied, not symlinked** — a
symlink loops the observer — so repo edits only take effect after
deploying with the rsync command in `omniwm/AGENTS.md`. The host
app (`/Applications/OmniWM.app`, Homebrew Cask) owns
`~/.config/omniwm/shell/default/` (managed, refreshed on app update)
and other live-only style folders (`duskline/`, `wayline/`, `lake/`,
`vitreus/`, `nocturne/`, `av-bottom/`, `duskline-av/`, `media-artwork/`,
`themes/`). The active profile is `duskline`, defined in the root
`shell.luau`; `~/.config/omniwm/shell/duskline/shell.luau` is a dormant
style folder, not the loaded config. Local widgets live under
`omniwm/.config/omniwm/shell/widgets/`; `agents`, `audio-visualizer`,
`media-bar`, `media-island`, `now-playing`, `caffeinated`, `bar-pad*`
are local-only (no upstream counterpart); `workspaces`, `volume`,
`apple-menu`, `calendar`, `omniwm/.config/omniwm/shell/lib/look.luau`
and `omniwm/.config/omniwm/shell/lib/calendar.luau` are forks/overrides
of managed files. Verify with `omniwmctl query shell-widgets
--format json` (`problems: []`) and
`python3 omniwm/scripts/check-docs.py --live` (compares live vs repo).

### Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `omniwm/.config/omniwm/shell/shell.luau` | Root shell config; `profiles.duskline` is active | Bar placements, widget settings; edits here only matter after deploy |
| `omniwm/AGENTS.md` | Router: deploy/verify commands, traps, rollback | Read before any shell edit |
| `omniwm/scripts/check-docs.py` | Docs-policy gate incl. `--live` repo/live comparison | Run before committing; CI runs it too |
| `omniwm/.config/omniwm/shell/widgets/agents/poll.py` | Agent harness usage poller | OMP tracking added this session |
| `omniwm/.config/omniwm/shell/widgets/workspaces/init.luau` | Fork of managed workspaces widget | Stale vs 0.9.6: missing `hideInactiveIcons` |
| `yazi/.config/yazi/plugins` | Gitlink `160000 1ef5fe02…`, no `.gitmodules` | Dirt is inside the submodule, not the parent repo |

### Key Patterns Discovered

- `omniwm.store` is per-widget; cross-widget sync uses
  `shell trigger <widget> <event> …` from island handlers.
  `omniwm.run("shell set …")` / `config.set` do not publish
  `ctx.data.vars` — use `omniwmctl shell set <var> <val>`.
- Component `omniwm.run` accepts host commands only; shell redirection
  is rejected. Bar-widget handlers may run shell commands.
- `ui.shape` has no fill (parent `ui.glass` supplies colour); one shape
  per glass (host uses only the first mask shape). Spectrum specs
  need `taper = 1`; `fullWidth = true` breaks the spectrum strip.
- Widget options use `active`, not reserved `enabled`.
- Deploy command (never add `--delete`: live has upstream/generated
  files): `git -C ~/dotfiles/omniwm/.config/omniwm/shell ls-files -z
  -- . ':!*.md' | rsync -a --from0 --files-from=- <src>/ ~/.config/omniwm/shell/`
- Profile edits need a switch cycle (`omniwmctl shell profile <other>`
  then back); widget `init.luau`/`look.luau` edits reload live.
- `check-docs.py` enforces greppable widget traps (reserved options,
  host-table iteration, spectrum taper/placement, component shell
  commands) and is the pre-commit gate.
- Commits in this repo use the selective `commit` namespace
  (`await commit.draft()`, `take`/`only`, `commit(...)`), which
  commits only the lines this agent wrote and leaves other work
  untouched. `git add`/`git commit` are not to be used in a shared
  worktree.

## Work Completed

### Tasks Finished

- [x] Pre-upgrade branch `pre-upgrade/omniwm-0.9.5` created at
      `8760ac2`, dirty worktree preserved via stash push/pop, then
      deleted after upgrade verification (same commit as `main`, so
      no history lost).
- [x] Upgraded OmniWM 0.9.5 → 0.9.6; verified all 17 widgets load
      with `problems: []` and no fork regressions. Release notes
      confirm no config keys removed; only `workspaces` needed a
      rebase for the new `hideInactiveIcons` option.
- [x] Deployed repo `shell/` to live; `check-docs.py --live` passed
      (18/18). This surfaced and fixed pre-existing drift: live
      `shell.luau` was an older copy (height 32, no pads/control-center).
- [x] Removed `bar-pad`, `bar-pad-end`, `omniwm` and `control-center`
      from the `duskline` profile only (placements, `priority`, and
      the dead `widgets.omniwm.iconColor` entry); deployed and
      verified after profile cycle (17/17 loaded).
- [x] Committed and pushed 5 commits to `origin/main` (see
      "Files Modified" / commit list below). Worktree is clean except
      the yazi submodule dirt.

### Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| `omniwm/.config/omniwm/shell/shell.luau` | Removed `bar-pad`/`bar-pad-end`/`omniwm`/`control-center` from `duskline` placements + `priority`, dropped `widgets.omniwm` entry; `trackOmp = true` added to `duskline` agents config | GUI settings edits don't survive reload; `shell.luau` is the source of truth |
| `omniwm/.config/omniwm/shell/widgets/agents/poll.py` | Added `usage_omp` and `omp_limits` (+138 lines): reads `~/.omp/agent/sessions` ledgers, deduped by `(responseId, id)`, plus `omp usage --json` provider limits | OMP (oh-my-pi) tracking in the agents widget |
| `omniwm/.config/omniwm/shell/widgets/agents/init.luau` | OMP in `ORDER`/`LABELS`; running count only while running, no reserved idle slot; flask glyph in default colour | UI for OMP tracking |
| `omniwm/.config/omniwm/shell/widgets/agents/settings.luau` | Added `trackOmp` boolean (default true) | OMP tracking toggle |
| `omniwm/.config/omniwm/.sakana/**` | Deleted all 32 accidentally-tracked files (history + session transcripts from `0057b71`) | Runtime logs, not config; directory already gone from disk |
| `snapshots/2026-12-20-oh-my-posh-switch/` | Added 6 pre-switch backup files + `SHA256SUMS.txt` | Preserves oh-my-posh switch rollback state; checksums verified |

### Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Branch before upgrade, keep worktree dirty | Commit first vs stash | Stash push/pop preserved uncommitted agents/OMP edits on the new branch; no commit was forced |
| Commit bar cleanup and agents/OMP separately | One combined commit | `shell.luau` was shared between both; selective `commit` draft split hunks by author |
| Leave `.sakana` deletions + `snapshots/` uncommitted initially, then commit them on "yes" | All-at-once vs split | First two commits were the session's own work; pre-existing dirt committed separately after explicit confirmation |
| Did not commit the yazi submodule dirt | Commit pointer / commit inside submodule | No `.gitmodules` entry and pointer unchanged (`1ef5fe02`); dirt is uncommitted work inside the submodule, not a parent-repo change |
| Did not rebase the `workspaces` fork onto 0.9.6 | Rebase now vs leave | Only delta is the new optional `hideInactiveIcons` option; fork loads fine. Deferred, not broken |

## Pending Work

## Immediate Next Steps

1. Decide on the yazi submodule dirt: `cd yazi/.config/yazi/plugins`
   and either commit the 23 `README.md` deletions + untracked
   `mediainfo.yazi/`, `yatline.yazi/`, `yatline/` inside the
   submodule, or restore it (`git -C yazi/.config/yazi/plugins
   checkout -- .` / clean untracked). Parent repo pointer is already
   correct — no parent commit is needed either way.
2. Optionally rebase `omniwm/.config/omniwm/shell/widgets/workspaces/init.luau` +
   `settings.luau` onto the 0.9.6 managed files to gain
   `hideInactiveIcons` (diff against
   `~/.config/omniwm/shell/default/widgets/workspaces/` first; local
   deltas are the jelly trail, `solidBlack` colour fallback, and
   `showColumnGroups`).
3. If committing this handoff, use the selective `commit` namespace
   (`.claude/handoffs/` is currently untracked, not ignored).

### Blockers/Open Questions

- [ ] Yazi submodule has no `.gitmodules` mapping — if the user wants
      the pointer tracked properly, a `.gitmodules` entry (and
      `git submodule absorbgitdirs` / `git submodule init`) is needed
      first. Suggested: handle inside the submodule repo instead.

### Deferred Items

- `workspaces` fork rebase onto 0.9.6 (optional; only the
  `hideInactiveIcons` feature is missing).
- Adding `.sakana/` to `.gitignore` to prevent re-tracking (not yet
  done; the files were removed, the ignore rule was not added).
- Live-only `duskline/` style folder tracking (open question from
  `~/.config/omniwm/shell/widgets/NOTES.md`, pre-existing).

## Context for Resuming Agent

## Important Context

- `main` == `origin/main` at `0f50737`; pushes are fast-forward only.
  The 5 commits this session: `c95e20e` (bar cleanup), `2d5565c`
  (agents/OMP), `11b86c5` + `fcf46cd` (`.sakana` removal, split by
  the selective-commit path matching), `0f50737` (`snapshots/`).
- The `.sakana` removal was split into two commits because
  `commit.draft().take("omniwm/.config/omniwm/.sakana")` matched
  nothing; `take("omniwm/.config/omniwm/.sakana/**")` worked. No
  loss — all 32 files are gone from the index.
- Live state is verified good: OmniWM 0.9.6 installed, `profile:
  duskline`, `problems: []`, 17/17 widgets loaded, `check-docs.py
  --live` passes (18/18). Repo `shell/` and live `~/.config/omniwm/shell/`
  are in sync (deployed this session; no `--delete` used).
- The tracked `NOTES.md` under the repo's widget dir was deleted in
  an earlier commit (the live copy still exists at
  `~/.config/omniwm/shell/widgets/NOTES.md` and is the current
  source of widget traps / upstream-diff commands).
- User-facing behaviour confirmed: GUI "settings" edits to bar
  placements do not persist — always edit `shell.luau` and redeploy.

### Assumptions Made

- The `.sakana` directory was intentionally deleted by the user
  (it was absent from disk before this session), so committing its
  removal was safe.
- `snapshots/` contents are a deliberate pre-switch backup worth
  tracking (user confirmed "yes" to committing the leftovers).
- The yazi submodule dirt is the user's own in-progress work and
  should not be force-committed from the parent repo.

### Potential Gotchas

- Do not `git add`/`git commit`/`git stash`/`git checkout --` in this
  shared worktree — use the selective `commit` namespace. A whole-file
  `take()` on a partially-owned file refuses (e.g. `shell.luau` had a
  pre-existing `trackOmp` line); inspect with `show(path)` and take
  named units.
- `commit.draft()` reports other programs' edits as "Unrecorded" —
  they are not preselected. Taking them requires an explicit `take`.
- `git -C yazi/.config/yazi/plugins` fails if run from
  `omniwm/.config/omniwm` (relative path); always `cd /Users/rg8/dotfiles`
  first.
- `omniwmctl query shell-widgets` shows `bar-pad`/`bar-pad-end` as
  `loaded` with empty `placements: []` after removal — that is
  correct (registered definitions, not on any bar), not a failure.
- `check-docs.py --live` must be run from the repo root
  (`python3 omniwm/scripts/check-docs.py --live`); running it from
  `omniwm/.config/omniwm` fails with a bad path.

## Environment State

### Tools/Services Used

- Homebrew Cask `omniwm` 0.9.6 (auto updates); `omniwmctl` CLI.
- `rsync` for shell deploys; `python3 omniwm/scripts/check-docs.py`.
- `commit` namespace (eval) for selective commits; `git` only for
  read/inspect and `fetch`/`push` after verifying fast-forward.

### Active Processes

- OmniWM running (user's window manager); no background jobs started
  by this session.

### Environment Variables

- None relevant. No secrets used or recorded.

## Related Resources

- `omniwm/AGENTS.md` — deploy/verify commands and traps.
- `~/.config/omniwm/shell/widgets/NOTES.md` — widget traps and
  upstream-diff commands (live copy only).
- OmniWM 0.9.6 release notes: https://github.com/OmniNull/OmniWM/releases/tag/v0.9.6
  ("No configuration keys were removed.")
- Repo: https://github.com/rgworldz/dotfiles.git

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
