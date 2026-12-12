# audio-visualizer

Lightweight audio visualizer for OmniWM. Bars are `ui.shape{ spectrum = … }`
elements masked into `ui.glass` (`ui.shape` has no fill of its own): the host
owns the FFT and springs each bar, so the widget does no polling, timers, or
per-frame Luau work. Same mechanism as Vitreus's built-in visualiser.

Requires spectrum access: allow **System Audio Recording** for OmniWM
(System Settings → Privacy & Security). Click the bar item for a popout with
the current access state, host bar count, and tempo.

## Toggle from the media island

The expanded Now Playing view (`widgets/now-playing/component.luau`) has a
waveform button (left of ⏮). It sends `shell trigger … toggle-av` to both
strip widgets; each flips its own store flag (`avOn`), which its render
gates on. The button icon tracks its own clicks (plus the vars override
below). (Component-context `run()` rejects shell strings, `shell set`
from Luau doesn't publish `ctx.data.vars`, and stores are per-widget —
trigger+store is the channel that works. Toggling via CLI trigger
desyncs the icon until the next button click.)

## Placements

Settings live in `profiles.<name>.widgets["audio-visualizer"]` (see
`settings.luau`). Pick one surface per profile.

### 1. Top bar, wide fill both sides (default in duskline)

No capsule/pill: bars sit directly on the bar surface (`ui.row`, not
`look.bar`). The host lays the bar out in flow, so each strip widens its
group and pushes the other icons — neither side paints behind the leading
or trailing widgets, and both stop clear of the centred island pill.

The host dedupes bar widgets by name, so the left strip is a twin widget
id (`audio-visualizer-left`, a thin wrapper; shared code in
`shell/lib/av-bars.luau`) with `reverse = true` so low bands sit nearest
the pill on both sides and the spectrum reads continuously across it:

```lua
leading  = { …, "scratchpads", "audio-visualizer-left" },
trailing = { "audio-visualizer", "caffeinated", … },
widgets = {
    ["audio-visualizer"] = {
        bars = 48, barWidth = 3, gap = 3,
        fill = true, fillWidth = 320,   -- px; wider = longer strip
        sensitivity = 1.2,
    },
    ["audio-visualizer-left"] = {
        bars = 48, barWidth = 3, gap = 3,
        fill = true, fillWidth = 320,
        reverse = true, sensitivity = 1.2,
    },
},
```

Bars spread across `fillWidth` (`gap = 0` in fill mode); plain mode
(no `fillWidth`) is a compact intrinsic-width strip.
At the top, the `center` slot is clipped to the island-pill zone and the
pill covers it, so use leading/trailing there. At the bottom there is no
pill, and center renders fine (see `duskline-av` below).
Island-root/component surfaces were pruned (2026-12-12 audit): they never
rendered in this environment, and the bar slots cover the placements.

### 2. Bottom of the screen (`duskline-av` profile)

Copy the profile and set `workspaceBar.position = "bottom"` — the whole bar
moves to the bottom edge. In `duskline-av` both strips live in `center`
(reversed left + normal right), mirrored around screen center — there is
no pill at the bottom to cover them. A ready
`duskline-av` profile + style folder is wired in the live `shell.luau`
(style folders are live-only, like `duskline/`; recreate with a minimal
`style.luau` whose `name` matches the profile key, plus a `shell.luau`
defaulting `workspaceBar.position = "bottom"`).

## Options

Defined by `settings.luau` (single source of truth for names/defaults/ranges).
Runtime gate, in order: profile `active` → shell var `av_enabled` → store
`avOn` (set by the island button via trigger). Any "off" hides the strip.

## Deploy

Copy this folder, `audio-visualizer-left/`, and `shell/lib/av-bars.luau` to their live counterparts under `~/.config/omniwm/shell/`
(repo copy is canonical; widget edits reload live, `shell.luau` placement
edits need a profile switch cycle to apply). Verify with
`omniwmctl query shell-widgets` — `audio-visualizer` should be `loaded`
with no `problems`. Note `enabled` is a reserved option name in OmniWM —
hence `active`.
