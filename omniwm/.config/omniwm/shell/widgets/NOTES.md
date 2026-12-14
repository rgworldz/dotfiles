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

## 0.9.5 API changes (2026-12-14)

- `omniwm.l10n` was **removed** (it is not in `omniwm.d.luau`); managed
  widgets use plain strings now. Every local override does the same; format
  args use `string.format`. Symptom of a missed call: widget `state: failed`
  with `attempt to call a nil value` at the first `l10n` line.
- Override `clock` was dropped (no local change; default gains meridiem +
  fixed reserve). `apple-menu` is kept: the managed default renders a
  zero-width box unless `bar.style.hidesMenuBar` is true, which is false for
  inset / not-full-width bars even when the macOS menu bar is auto-hidden, so
  the local copy always draws the Apple logo.
- `workspaces` was rebased onto the 0.9.5 managed file (column groups, tight
  fallback, measured labels, marker rect) with the jelly trail re-applied;
  `showColumnGroups` added to its `settings.luau`.
- The live-only `duskline/` style was ported the same way (`duskline/lib/look.luau`).
  It now diffs against 0.9.5 Wayline only by its intentional 24h clock
  (no meridiem, `reserve = "00:00"`) and `hover = "foreground/0"`.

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

- Single strip (`audio-visualizer`): trailing at top, `center` in
  bottom-bar profiles. The mirrored left twin was pruned 2026-12-13.
- Spectrum shapes do NOT render when `workspaceBar.fullWidth = true`
  (tested 2026-12-13: feed granted with 60 host bars, zero drawn) —
  keep `fullWidth = false` for a working visualizer.
- Spectrum spec needs explicit `taper = 1`: without it the strip renders
  in `trailing` but not `leading` (tested 2026-12-13).
- Spread bars to `fillWidth / bars` with row `gap = 0` in fill mode, or the
  row overflows its box into the next widget.
- Toggle: island/media-bar buttons send absolute
  `shell trigger audio-visualizer toggle-av on|off`; the widget flips its
  store flag (off by default). Component-context `run()` rejects shell
  strings; stores are per-widget. Manual override that still works:
  `omniwmctl shell set av_enabled 0` hides the strip.
- Option named `active`, not `enabled` (reserved by OmniWM).

## Pending

- `shell/duskline/` style folder is live-only (not tracked); deciding whether
  to track it under stow remains open.
