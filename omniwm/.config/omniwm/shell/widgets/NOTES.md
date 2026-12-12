# Local widget overrides — traps and update checks

Code + `settings.luau` schemas own feature behaviour. This file keeps only
non-obvious traps and update commands. Router: `omniwm/AGENTS.md`.

## Shell font (OpenMono)

- `shell/lib/look.luau` overrides managed `default/lib/look.luau`; its `text`
  hook sets `font = "OpenMono"` when a widget passes none.
- Font `.ttf` copies live in `~/.config/omniwm/shell/fonts/` (real files;
  OmniWM rejects symlinks/outside files). Intentionally not in this repo.
- Font change needs OmniWM restart; `look.luau` edits reload live.
- After an OmniWM update, port managed changes into the override:

```sh
diff -u "$HOME/.config/omniwm/shell/default/lib/look.luau" \
        "$HOME/.config/omniwm/shell/lib/look.luau"
```

## workspaces / volume forks

- Both fork managed widgets; diff against upstream after updates:

```sh
diff -u "$HOME/.config/omniwm/shell/default/widgets/workspaces/init.luau" \
        "$HOME/.config/omniwm/shell/widgets/workspaces/init.luau"
diff -u "$HOME/.config/omniwm/shell/default/widgets/volume/init.luau" \
        "$HOME/.config/omniwm/shell/widgets/volume/init.luau"
```

- workspaces: `trailSpeed` multiplies OmniWM's own
  `general.animationSpeed` division — widget applies only `trailSpeed`.
- volume: local change is icon-only (no percent readout in bar; popout stock).

## audio-visualizer (`lib/av-bars.luau`, see its README)

- Spectrum shapes render in leading/trailing and in bottom-bar `center`;
  top-bar `center` is clipped to the island-pill zone and covered by the pill.
- Host dedupes bar widgets by name → left strip needs `audio-visualizer-left`.
- Spread bars to `fillWidth / bars` with row `gap = 0` in fill mode, or the
  row overflows its box into the next widget. `taper` is a per-bar level
  multiplier (`0` = invisible, `1` = full).
- Toggle: island button sends absolute `shell trigger … toggle-av on|off`;
  each widget flips its own store flag. Component-context `run()` rejects
  shell strings; stores are per-widget. Manual override that still works:
  `omniwmctl shell set av_enabled 0` hides both strips.
- Option named `active`, not `enabled` (reserved by OmniWM).

## Pending

- `shell/duskline/` style folder is live-only (not tracked); deciding whether
  to track it under stow remains open.
