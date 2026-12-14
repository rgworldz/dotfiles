-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

-- Local: always draw the Apple menu. The managed default returns a zero-width
-- box unless bar.style.hidesMenuBar is true, which is false for inset/not
-- full-width bars even when the macOS menu bar is auto-hidden.
function render(ctx: Context)
    local style = ctx.data.bar.style
    local size = style.height - 4
    local icon = math.floor(size * 0.53)
    local foreground = style.solidBlack and "#FFFFFF" or "foreground"
    return ui.stack{ w = size, h = size, onClick = "menu apple", help = "Apple Menu",
        ui.symbol{ name = "applelogo", size = icon, w = icon, h = icon, color = foreground } }
end
