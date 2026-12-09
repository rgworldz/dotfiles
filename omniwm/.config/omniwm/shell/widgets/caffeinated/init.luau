-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

local look = require("../lib/look")

local localActive = false
local localUntil: number? = nil
local localPresetSeconds: number? = nil

local PRESETS = {
    { label = "15 minutes", seconds = 15 * 60 },
    { label = "30 minutes", seconds = 30 * 60 },
    { label = "1 hour", seconds = 60 * 60 },
    { label = "2 hours", seconds = 2 * 60 * 60 },
}

local function formatRemaining(untilTs: number?): string?
    if not untilTs then
        return nil
    end
    local diff = untilTs - os.time()
    if diff <= 0 then
        return nil
    end
    local mins = math.ceil(diff / 60)
    if mins >= 60 then
        local h = math.floor(mins / 60)
        local m = mins % 60
        return if m > 0 then string.format("%dh %dm", h, m) else string.format("%dh", h)
    end
    return string.format("%dm", mins)
end

local function currentState(ctx)
    local awake = ctx.state and ctx.state.awake
    if awake ~= nil then
        if not awake.on and localActive then
            -- Fall back to local state if external state hasn't caught up yet
            if localUntil and localUntil <= os.time() then
                localActive = false
                localUntil = nil
            end
        else
            localActive = awake.on
            localUntil = awake["until"] or localUntil
        end
    elseif localUntil and localUntil <= os.time() then
        localActive = false
        localUntil = nil
    end

    return {
        on = localActive,
        remaining = if localActive then formatRemaining(localUntil) else nil,
    }
end

local function turnOff()
    localActive = false
    localUntil = nil
    localPresetSeconds = nil
    omniwm.run("pkill -x caffeinate")
end

local function turnOn(seconds: number?)
    localActive = true
    localPresetSeconds = seconds
    if seconds then
        localUntil = os.time() + seconds
        omniwm.run(string.format("pkill -x caffeinate; caffeinate -di -t %d >/dev/null 2>&1 &", seconds))
    else
        localUntil = nil
        omniwm.run("pkill -x caffeinate; caffeinate -di >/dev/null 2>&1 &")
    end
end

local function menuRow(icon: string, label: string, onClick: () -> (), width: number, active: boolean?)
    return ui.row{
        w = width - 24,
        gap = 10,
        padX = 10,
        padY = 7,
        radius = look.radius(8),
        fill = if active then "foreground/0.08" else nil,
        hover = "foreground/0.12",
        onClick = onClick,
        look.glyph{
            name = icon,
            w = 15,
            h = 15,
            color = if active then "accent" else "secondaryForeground",
        },
        look.text{
            text = label,
            size = 13,
            weight = if active then "medium" else "regular",
            grow = 1,
            color = if active then "accent" else "foreground",
        },
        if active
            then look.glyph{ name = "checkmark", w = 12, h = 12, color = "accent" }
            else ui.box{ w = 0, h = 0 },
    }
end

function render(ctx)
    local state = currentState(ctx)
    local scale = look.scale(ctx)
    local vertical = ctx.data.bar.style.vertical
    local symbolName = if state.on then "cup.and.saucer.fill" else "cup.and.saucer"
    local color = if state.on then "accent" else nil

    local props = {
        onClick = ui.popout,
        help = if state.on
            then (if state.remaining then "Caffeinated (" .. state.remaining .. ")" else "Caffeinated (On)")
            else "Caffeinated (Off)",
        gap = if vertical then 1 else 5 * scale,
        look.barGlyph(ctx, { name = symbolName, size = 14 * scale, color = color }),
    }

    if state.remaining then
        props[#props + 1] = look.text{
            text = state.remaining,
            size = if vertical then 10 * scale else 12 * scale,
            color = "accent",
        }
    end

    return look.bar(ctx, props)
end

function popout(ctx)
    local state = currentState(ctx)
    local width = look.width

    local statusCard = look.group{
        w = width,
        ui.row{
            w = width - 24,
            gap = 12,
            padX = 4,
            padY = 2,
            radius = look.radius(10),
            hover = "foreground/0.06",
            onClick = function()
                if state.on then
                    turnOff()
                else
                    turnOn(nil)
                end
            end,
            ui.stack{
                w = 36,
                h = 36,
                radius = look.radius(18),
                fill = if state.on then "accent" else "foreground/0.12",
                look.glyph{
                    name = if state.on then "cup.and.saucer.fill" else "cup.and.saucer",
                    w = 17,
                    h = 17,
                    color = if state.on then "accentForeground" else "secondaryForeground",
                },
            },
            ui.column{
                gap = 2,
                center = false,
                grow = 1,
                look.text{
                    text = if state.on then "Keeping Mac Awake" else "Sleep Allowed",
                    size = 13,
                    weight = "medium",
                },
                look.text{
                    text = if state.on
                        then (if state.remaining then state.remaining .. " remaining · Tap to stop" else "Indefinite · Tap to stop")
                        else "Display & system · Tap to start",
                    size = 11,
                    color = "secondaryForeground",
                },
            },
        },
    }

    local presetsCard = { w = width, gap = 2 }
    presetsCard[#presetsCard + 1] = menuRow("infinity", "Indefinite", function()
        turnOn(nil)
    end, width, state.on and localPresetSeconds == nil)

    for _, preset in PRESETS do
        presetsCard[#presetsCard + 1] = menuRow("clock", preset.label, function()
            turnOn(preset.seconds)
        end, width, state.on and localPresetSeconds == preset.seconds)
    end

    local rows = {
        w = width,
        gap = 10,
        center = false,
        ui.row{
            w = width,
            look.text{ text = "Caffeinated", size = 14, weight = "semibold", grow = 1 },
            look.text{
                text = if state.on then (state.remaining or "On") else "Off",
                size = 13,
                color = if state.on then "accent" else "secondaryForeground",
            },
        },
        statusCard,
        look.group(presetsCard),
    }

    return look.panel(ctx, { w = width + 28, ui.column(rows) })
end
