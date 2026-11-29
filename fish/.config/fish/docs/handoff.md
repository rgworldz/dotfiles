# Fish session handoff

Session date: 2026-11-29. Working directory: `fish/.config/fish/`.

## Completed changes

- Renamed config-file shortcuts in `config.fish` from `*cf` to `*cfg`.
- Removed the stablebar shortcut (`sbcf` / `sbcfg`). Live names are `fcfg`, `ffcfg`, `bcfg`, `kcfg`, `scfg`, `acfg`, and `yzcfg`.
- Added `alias vim 'nvim'` (guarded by `if command -q nvim`) in `config.fish`. Confirmed only Homebrew `neovim` is installed (no Homebrew `vim` formula) and `EDITOR`/`VISUAL` are already `nvim` in `fish_variables`.

## Verification

- `fish -n config.fish` passed (exit code 0).
- New names are not loaded in an already-open shell until `reload` or a new session.

## Modified files

- `config.fish`
- `docs/handoff.md` (this file)

## Current blockers

- None.

## Exact next step

- Run `reload` (or open a new shell) so `*cfg` and the `vim` -> `nvim` alias are loaded. `config.fish.bak.1795513599` still has the old names, including `sbcf`; do not source it.
