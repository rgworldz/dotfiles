# Yazi Configuration Handoff

## Current State Summary

The Yazi configuration is now managed from `~/dotfiles/yazi/.config/yazi` through GNU Stow. The live `~/.config/yazi` tree points at the package files, and the prior live config remains backed up. The yatline statusline was recolored to match the existing Scene palette.

## Current state

- The Yazi Stow package is at `~/dotfiles/yazi/.config/yazi`.
- `~/.config/yazi` is managed by GNU Stow with `--no-folding`; its config files and plugin files link into the package, while directories remain directories.
- The pre-Stow live config was retained at `~/.config/yazi.pre-stow-20261130-060436`.
- Dotfiles Stow configuration is `~/dotfiles/.stowrc` with `--target=~` and `--no-folding`.
- Yazi uses the `yatline` plugin configured in `init.lua`. Its colors follow the Starship `scene` palette and Kitty Scene theme: jade active sections, dark green backgrounds, muted text, pink/red status accents, rounded powerline ends, and centered dot separators.
- Existing statusline components and layout are preserved. Restart Yazi to see the updated styling.
- Markdown documentation, including plugin READMEs and this handoff, is in `docs/` with subfolders preserved.

## Recent work

- Created the Yazi Stow package from the live config and ran `stow yazi` from `~/dotfiles`.
- Updated `init.lua` to use the Scene palette and Kitty-like rounded segmented styling.
- Added this handoff under `docs/`.
- Moved the existing plugin Markdown files into `docs/plugins/` while preserving their plugin subdirectories.

## Important files

- `init.lua` — yatline layout, separators, and palette.
- `package.toml` — plugin dependencies, including yatline and mediainfo.
- `yazi.toml` — manager, opener, and previewer settings.
- `keymap.toml` — key bindings.
- `docs/` — plugin documentation and handoff notes.

## Important Context

The Stow setup uses `--no-folding`, so `~/.config/yazi` remains a real directory containing symlinked files and plugin entries rather than becoming one directory symlink. The backup is `~/.config/yazi.pre-stow-20261130-060436`. The dotfiles repository contained unrelated SketchyBar modifications before this work; leave them intact.

## Immediate Next Steps

1. Restart Yazi and confirm the statusline renders as expected.
2. Keep future Markdown documentation under `docs/`.

## Next steps

1. Restart Yazi and confirm the statusline renders as expected.
2. If reverting Stow, preserve the package and backup; do not copy the backup over the stowed links without first removing the links.
3. Dotfiles already had unrelated modified SketchyBar files before the Yazi package was added. Keep those changes intact.
