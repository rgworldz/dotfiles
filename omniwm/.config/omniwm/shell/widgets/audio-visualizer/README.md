# audio-visualizer

Single-strip spectrum visualizer for OmniWM, rebuilt 2026-12-13 as one
self-contained widget (supersedes the earlier twin-strip + `lib/av-bars`
design, both deleted).

Bars are `ui.shape{ spectrum = … }` masked into `ui.glass` — the host owns
the FFT and springs each bar, so the widget does no polling or timers.
Presence in a profile placement is the on switch: there is no store/var
gate and no toggle button anywhere. Remove it from the placement to
remove it from the bar.

Requires **System Audio Recording** permission for OmniWM (System
Settings → Privacy & Security → Screen & System Audio Recording).
Click the strip for a popout with the host access state and bar count;
without permission the bars rest invisible at inset height.

## Placements

Settings live in `profiles.<name>.widgets["audio-visualizer"]` (see
`settings.luau`: `bars`, `barWidth`, `fillWidth`, `height`, `color`,
`sensitivity`).

- `duskline`: last item in `leading`, `fillWidth = 420` (spread bars).
- `duskline-av` / `av-bottom`: single strip in `center` at the bottom
  (no island pill there to cover it). Their style folders are live-only.

Bars spread across `fillWidth` with row `gap = 0` in fill mode; with
`fillWidth = 0` the strip is compact intrinsic width (bar pitch + 2px).
At the top bar, `center` is clipped to the island-pill zone, so use
`leading`/`trailing` there.
