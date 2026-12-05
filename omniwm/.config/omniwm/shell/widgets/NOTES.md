# Local widget overrides

## Shell font

The shell uses the plain **OpenMono** family for all `look.text` calls.

- `shell/lib/look.luau` is a top-level library override. It shadows the managed `shell/default/lib/look.luau` and adds the `text` hook that sets `font = "OpenMono"` when a widget does not pass one.
- Font files live in `~/.config/omniwm/shell/fonts/` as real `.ttf` copies (OmniWM rejects symlinks and files outside that folder). They are intentionally not in this repo.
- Faces copied: Regular, Italic, Light, Light Italic, Medium, Medium Italic, SemiBold, SemiBold Italic, Bold, Bold Italic.
- Adding or changing a font file requires restarting OmniWM; editing `look.luau` reloads live.

If the managed `default/lib/look.luau` changes after an update, port its new contents into the override:

```sh
diff -u "$HOME/.config/omniwm/shell/default/lib/look.luau" \
        "$HOME/.config/omniwm/shell/lib/look.luau"
```

## workspaces

- Forked from OmniWM 0.8.0 `default/widgets/workspaces`.
- Local changes:
  - Jelly trail animation for the focused workspace marker (`origin` → `stretch` → `settle`), drawn behind the workspace row.
  - `trail` boolean: master on/off switch (enabled in `shell/shell.toml`).
  - `trailSpeed` number: 1×–4× multiplier, 0.25 steps, default 1×.
- Timing: `duration = 0.20s / (trailSpeed × general.animationSpeed)`.
  OmniWM already divides shell animation durations by `general.animationSpeed`; the widget only applies `trailSpeed`.

## volume

- Forked from the current `default/widgets/volume`.
- Local change: icon only — the text/percent readout is removed from the bar item. The popout is unchanged.

### After an OmniWM update

OmniWM replaces the managed widget in `shell/default/widgets/workspaces`. Review what changed upstream and port anything you want into this override:

```sh
diff -u "$HOME/.config/omniwm/shell/default/widgets/workspaces/init.luau" \
        "$HOME/.config/omniwm/shell/widgets/workspaces/init.luau"
```

Keep `settings.toml` (OmniWM 0.8.0 reads widget options from TOML) and `settings.luau` (current upstream format) in sync.

The same update check applies to `volume`:

```sh
diff -u "$HOME/.config/omniwm/shell/default/widgets/volume/init.luau" \
        "$HOME/.config/omniwm/shell/widgets/volume/init.luau"
```
