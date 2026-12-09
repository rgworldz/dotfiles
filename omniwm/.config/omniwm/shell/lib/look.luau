-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

local FONT = "FantasqueSansM Nerd Font"

return require("./skin")({
    capsules = true,
    hover = "foreground/0",
    commandPalettePanel = function(_, props)
        props.radius = 28
        props.material = "glass"
        props.center = false
        return ui.column(props)
    end,
    text = function(props)
        if props.color == nil and props.role == "secondary" then
            props.color = "secondaryForeground"
        end
        props.role = nil
        if props.font == nil then
            props.font = FONT
        end
        return ui.text(props)
    end,
})
