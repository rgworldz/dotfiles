# Local widget overrides — traps and update checks

Code + `settings.luau` schemas own feature behaviour. This file keeps only
non-obvious traps and upstream-diff commands. Router: `omniwm/AGENTS.md`.

## Repo copy vs live copy

`~/.config/omniwm/shell/` is a real directory, not a stow symlink. Editing the
repo file changes nothing on screen, and `omniwmctl query shell-widgets` still
reports `state: loaded, problems: []` because it reads the live file. Copy over
live, then verify:

```sh
cp ~/dotfiles/omniwm/.config/omniwm/shell/widgets/<w>/init.luau \
   ~/.config/omniwm/shell/widgets/<w>/init.luau
python3 ~/dotfiles/omniwm/scripts/check-docs.py --live
```

## Upstream forks (diff after OmniWM updates)

```sh
diff -u "$HOME/.config/omniwm/shell/default/lib/look.luau" "$HOME/.config/omniwm/shell/lib/look.luau"
diff -u "$HOME/.config/omniwm/shell/default/widgets/workspaces/init.luau" "$HOME/.config/omniwm/shell/widgets/workspaces/init.luau"
diff -u "$HOME/.config/omniwm/shell/default/widgets/volume/init.luau" "$HOME/.config/omniwm/shell/widgets/volume/init.luau"
```

## audio-visualizer traps (see its `README.md`)

- Top-bar `leading`/`trailing`: spectrum shapes do NOT render when
  `workspaceBar.fullWidth = true` (feed granted, zero drawn) — keep
  `fullWidth = false` there (enforced by `check-docs.py`). Bottom-bar
  `center` profiles (`duskline-av` has `fullWidth = true`) are unverified.
- Spectrum spec needs explicit `taper = 1`: without it the strip renders in
  `trailing` but not `leading`.
