-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

local look
look = require("./skin")({
    capsules = true,
    hover = "foreground/0",
    -- 24 h clock in the bar: macOS supplies "3:42 PM" (with a narrow no-break
    -- space before the meridian). Strip it and reserve the width of a 24 h
    -- string so the shrink-wrapped bar never re-centres.
    clockBar = function(ctx, m)
        local vertical = ctx.select("bar", "style", "vertical")
        local scale = look.scale(ctx)
        local time = string.gsub(m.time, "\u{202F}", " ")
        local props = { gap = if vertical then 0 else 8 * scale }
        if m.showIcon then
            props[#props + 1] = look.barGlyph(ctx, { name = "calendar" })
        end
        if vertical then
            props[#props + 1] = look.text{ text = m.hour, size = 11 * scale, weight = "medium" }
            props[#props + 1] = look.text{ text = m.minute, size = 11 * scale }
        else
            if m.showDate then
                props[#props + 1] = look.text{ text = m.date, size = 13 * scale, color = "secondaryForeground" }
            end
            props[#props + 1] = look.text{ text = (string.gsub(time, "%s*%a+$", "")), size = 13 * scale,
                weight = "medium", reserve = "00:00" }
        end
        return look.bar(ctx, props)
    end,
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
        return ui.text(props)
    end,
    -- Skin's bar, with capsules/backgrounds rendered as frosted glass
    -- material instead of the flat dark fill.
    bar = function(ctx, props)
        local bar = ctx.data.bar.style
        local scale = look.scale(ctx)
        local capsule = look.capsules and bar.transparent and bar.backgrounds
        local size = bar.height - 4
        props.gap = props.gap or 5 * scale
        props.pad = props.pad or 4 * scale
        props.radius = look.radius(6 * scale)
        if props.onClick or props.onRightClick then
            props.hover = props.hover or look.hover
        end
        if props.symbol then
            table.insert(props, 1, look.glyph{ name = props.symbol, size = look.px(ctx, "symbol"), color = props.tint })
        end
        if capsule then
            props.radius = size / 2
            props.material = "glass"
            props.fill = nil
            props.border = props.border or "border"
            props.borderWidth = props.borderWidth or 0.5
            local edge = math.max(0, math.round(size * 0.3) - props.gap)
            if not bar.vertical and not props.w then
                props.pad = 0
                table.insert(props, 1, ui.box{ w = edge, h = 1 })
                props[#props + 1] = ui.box{ w = edge, h = 1 }
            elseif bar.vertical and not props.h then
                props.pad = 0
                table.insert(props, 1, ui.box{ w = 1, h = edge })
                props[#props + 1] = ui.box{ w = edge, h = 1 }
            end
        elseif bar.backgrounds then
            props.material = "glass"
            props.fill = nil
        end
        props.symbol = nil
        props.tint = nil
        props.hue = nil
        props.joined = nil
        if capsule and props.w and props.w == props.h then
            props.pad = 0
            return ui.stack(props)
        end
        if bar.vertical then
            props.w = props.w or size
            return ui.column(props)
        end
        props.h = props.h or size
        return ui.row(props)
    end,
})

return look
