-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

function render(ctx: Context)
    local style = ctx.data.bar.style
    if not style.hidesMenuBar then
        return ui.box{ w = 0, h = 0 }
    end
    local size = 28
    local icon = 18
    local capsule = style.transparent and style.backgrounds
    local foreground = style.solidBlack and "#FFFFFF" or "foreground"
    return ui.stack{ w = size, h = size, onClick = "menu apple", help = omniwm.l10n("Apple Menu"),
        radius = if capsule then size / 2 else 4,
        hover = if style.solidBlack then "#FFFFFF1F" else "foreground/0.12",
        ui.symbol{ name = "applelogo", size = icon, w = icon, h = icon, color = foreground } }
end
