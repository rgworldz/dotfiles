# omniwm dotfiles — router

Stow package `omniwm/` → `~/.config/omniwm/`. `shell/` is copied live, not
symlinked (a symlink loops the observer). `settings.toml` is the tracked native
settings snapshot.

## Deploy and verify

```sh
src=~/dotfiles/omniwm/.config/omniwm/shell
git -C "$src" ls-files -z -- . ':!*.md' |
  rsync -a --from0 --files-from=- "$src/" ~/.config/omniwm/shell/
python3 scripts/check-docs.py --live
omniwmctl query shell-widgets --format json   # loaded? problems: []?
```

Do not add `--delete`: live contains upstream/generated files not tracked here.
`--live` compares every tracked non-Markdown shell file. Profile edits need a
switch cycle (`omniwmctl shell profile <other>` then back); widget
`init.luau`/`look.luau` edits reload live.

## Policy

Run `python3 scripts/check-docs.py` before committing (CI:
`.github/workflows/docs-policy.yml`). It enforces doc budgets and greppable
widget traps: reserved options, host-table iteration, spectrum placement/taper,
and component shell commands.

## Traps (hard-won)

- `omniwm.store` is per-widget. Cross-widget sync uses
  `shell trigger <widget> <event> …` from island handlers.
- Component `omniwm.run` accepts host commands only; shell redirection is
  rejected. Bar-widget handlers may run shell commands.
- `omniwm.run("shell set …")` and `config.set` do not publish `ctx.data.vars`;
  use `omniwmctl shell set <var> <val>`.
- Host drops bar widgets when total width overflows; trailing disappears first.
  Widest proven: strips 320+344 top, 240+240 bottom-center.
- `ui.shape` has no fill (the parent `ui.glass` supplies colour); use one shape
  per glass, because the host uses only the first mask shape.
- Spectrum needs System Audio Recording permission for OmniWM; without it bars
  rest at inset height.

## Rollback
Media tracker rollback steps: `omniwm/.config/omniwm/shell/widgets/media-bar/ROLLBACK.md`.
