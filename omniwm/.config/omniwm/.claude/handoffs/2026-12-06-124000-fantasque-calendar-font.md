# Handoff: FantasqueSansM Nerd Font + Calendar Font Size Adjustment

**Date:** 2026-12-06
**Workspace:** `/Users/rg8/dotfiles/omniwm/.config/omniwm`

## Summary
Changed OmniShell font from OpenMono to FantasqueSansM Nerd Font (matching Rex terminal) and increased calendar widget font sizes for better readability.

## Context
Continues from [2026-12-04-182925-openmono-shell-font-and-volume-icon.md](./2026-12-04-182925-openmono-shell-font-and-volume-icon.md) where OpenMono was configured as the global shell font.

## Changes Made

### 1. Font Change: OpenMono → FantasqueSansM Nerd Font

**File:** `shell/lib/look.luau`
- Changed `local FONT = "OpenMono"` to `local FONT = "FantasqueSansM Nerd Font"`
- This applies to all OmniShell widgets using `look.text` with default font

**Font Files:** `~/.config/omniwm/shell/fonts/`
- Removed 10 OpenMono `.ttf` files
- Copied 12 FantasqueSansM Nerd Font files from `~/Library/Fonts/`:
  - FantasqueSansMNerdFont-Bold.ttf
  - FantasqueSansMNerdFont-BoldItalic.ttf
  - FantasqueSansMNerdFont-Italic.ttf
  - FantasqueSansMNerdFont-Regular.ttf
  - FantasqueSansMNerdFontMono-Bold.ttf
  - FantasqueSansMNerdFontMono-BoldItalic.ttf
  - FantasqueSansMNerdFontMono-Italic.ttf
  - FantasqueSansMNerdFontMono-Regular.ttf
  - FantasqueSansMNerdFontPropo-Bold.ttf
  - FantasqueSansMNerdFontPropo-BoldItalic.ttf
  - FantasqueSansMNerdFontPropo-Italic.ttf
  - FantasqueSansMNerdFontPropo-Regular.ttf

**Restart Required:** Yes (font files require restart to load)

### 2. Calendar Font Size Adjustment

**File:** `shell/widgets/calendar/init.luau` (new override)
- Event title in bar: 13 → **14**
- Event countdown in bar: 13 → **14**

**File:** `shell/lib/calendar.luau` (new override)
- Month title: 14 → **15**
- Weekday headers: 11 → **12**
- Day numbers: 13 → **14**
- Event titles: 13 → **14**
- Event day/when: 11 → **12**
- Event countdown: 11 → **12**
- "No upcoming events": 13 → **14**

**Restart Required:** Yes (Lua source changes hot-reload, but restart ensures clean state)

## Architecture

Both overrides use OmniWM 0.9's top-level override mechanism:
- `shell/lib/look.luau` shadows `shell/default/lib/look.luau`
- `shell/lib/calendar.luau` shadows `shell/default/lib/calendar.luau`
- `shell/widgets/calendar/` shadows `shell/default/widgets/calendar/`

This approach survives OmniWM updates as managed files in `shell/default/` are not edited.

## Symlinks Created

| Live Path | Target | Purpose |
|-----------|--------|---------|
| `~/.config/omniwm/shell/lib/look.luau` | `../../../../dotfiles/omniwm/.config/omniwm/shell/lib/look.luau` | Global font override |
| `~/.config/omniwm/shell/lib/calendar.luau` | `../../../../dotfiles/omniwm/.config/omniwm/shell/lib/calendar.luau` | Calendar library override |
| `~/.config/omniwm/shell/widgets/calendar` | `../../../../dotfiles/omniwm/.config/omniwm/shell/widgets/calendar` | Calendar widget override |

## Verification

- OmniWM restarted successfully (PID 22571 → 22831)
- Font files copied to live fonts directory
- Symlinks verified and pointing to dotfiles
- No errors in shell log related to font loading

## Files Modified

| File | Change | Type |
|------|--------|------|
| `shell/lib/look.luau` | Font name change | Modified |
| `shell/lib/calendar.luau` | New file with increased font sizes | New |
| `shell/widgets/calendar/init.luau` | New file with increased font sizes | New |
| `~/.config/omniwm/shell/fonts/*.ttf` | Replaced OpenMono with FantasqueSansM Nerd Font | Replaced |

## Related Resources

- Rex terminal font: FantasqueSansM Nerd Font (from `defaults read com.superlogical.rex Workspace.terminalFontName`)
- Previous font handoff: [2026-12-04-182925-openmono-shell-font-and-volume-icon.md](./2026-12-04-182925-openmono-shell-font-and-volume-icon.md)
- OmniWM docs: https://omniwm.app/omnishell/configuration/development/

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
