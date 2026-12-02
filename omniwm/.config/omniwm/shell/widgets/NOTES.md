# Local widget overrides

## workspaces

- Forked from OmniWM 0.8.0 `default/widgets/workspaces`.
- Local changes:
  - Jelly trail animation for the focused workspace marker (`origin` → `stretch` → `settle`), drawn behind the workspace row.
  - `trail` boolean: master on/off switch (enabled in `shell/shell.toml`).
  - `trailSpeed` number: 1×–4× multiplier, 0.25 steps, default 1×.
- Timing: `duration = 0.20s / (trailSpeed × general.animationSpeed)`.
  OmniWM already divides shell animation durations by `general.animationSpeed`; the widget only applies `trailSpeed`.

### After an OmniWM update

OmniWM replaces the managed widget in `shell/default/widgets/workspaces`. Review what changed upstream and port anything you want into this override:

```sh
diff -u "$HOME/.config/omniwm/shell/default/widgets/workspaces/init.luau" \
        "$HOME/.config/omniwm/shell/widgets/workspaces/init.luau"
```

Keep `settings.toml` (OmniWM 0.8.0 reads widget options from TOML) and `settings.luau` (current upstream format) in sync.
