# audio-visualizer

Host-driven spectrum bars (`ui.shape{ spectrum = … }` masked into `ui.glass`);
no polling or timers in Luau.

- **Permission**: requires **System Audio Recording** for OmniWM (System
  Settings → Privacy & Security). Without it bars rest at inset height; click
  the strip for a popout with host access state.
- **Toggle**: on by default. Hide/show via
  `shell trigger audio-visualizer toggle-av on|off` or
  `omniwmctl shell set av_enabled 0` (renders a layout spacer when off).
- **Placements**: on the top bar, `center` is clipped to the island-pill zone,
  so use `leading`/`trailing` (`duskline`: last in `leading`, `fillWidth = 420`).
  Bottom-bar profiles (`duskline-av` / `av-bottom`) use `center`.
