-- SPDX-License-Identifier: GPL-2.0-only
-- Single-strip audio visualizer (rebuilt 2026-12-13).
-- Host-driven spectrum bars: ui.shape{spectrum=...} masked into ui.glass,
-- OmniWM feeds levels and springs each bar; no polling or timers in Luau.
-- Toggle gate below: on by default; `shell trigger … toggle-av` or
-- `av_enabled = "0"` renders a layout spacer instead of the strip.
-- Requires System Audio Recording permission for OmniWM (see popout).

local look = require("../lib/look")

local function num(ctx, name, default)
    local v = (ctx.data.settings or {})[name]
    if type(v) == "number" and v == v and math.abs(v) < math.huge then
        return v
    end
    return default
end

function render(ctx)
    local bars = math.clamp(math.floor(num(ctx, "bars", 32) + 0.5), 3, 96)
    local barWidth = math.clamp(num(ctx, "barWidth", 4), 1, 16)
    local fillWidth = math.clamp(num(ctx, "fillWidth", 0), 0, 4000)
    -- Toggle gate (popup/island waveform buttons flip via shell trigger):
    -- on by default; off renders a layout spacer so the bar never resizes.
    if omniwm.store.get("avOn") == false or (ctx.data.vars or {}).av_enabled == "0" then
        return ui.box{ w = if fillWidth > 0 then fillWidth else 0, h = 1 }
    end
    local heightOpt = math.clamp(num(ctx, "height", 0), 0, 400)
    local gain = math.clamp(num(ctx, "sensitivity", 1.2), 0.3, 3)
    local color = (ctx.data.settings or {}).color
    if type(color) ~= "string" or color == "" then
        color = "accent"
    end

    local barHeight = ctx.data.bar.style.height or 32
    local areaH = if heightOpt > 0 then heightOpt else math.max(8, (barHeight - 8) * 0.72)
    local spread = fillWidth > 0
    local cellW = if spread then math.max(barWidth, fillWidth / bars) else barWidth + 2

    local props = { onClick = ui.popout, help = "Audio Visualizer",
        gap = if spread then 0 else 2,
        align = "center", padX = 4, h = math.max(8, barHeight - 4) }
    if spread then
        props.w = fillWidth
    end
    for index = 1, bars do
        props[#props + 1] = ui.stack{
            key = "av-cell-" .. index, w = cellW, h = areaH, align = "bottom",
            ui.glass{
                key = "av-bar-" .. index, w = barWidth, h = areaH + 2,
                fill = color, backdrop = false, blend = 0,
                ui.shape{
                    key = "av-bar-" .. index .. "-shape",
                    w = barWidth, h = areaH + 2, radius = barWidth * 0.45, hit = false,
                    spectrum = {
                        band = (index - 0.5) / bars,
                        taper = 1,
                        gain = gain,
                        inset = 4,
                        threshold = 1,
                        response = 0.276,
                        bounce = 0.43,
                    },
                },
            },
        }
    end
    return ui.row(props)
end

function popout(ctx)
    local spectrum = ctx.data.spectrum
    local access = spectrum and spectrum.access or "unknown"
    local bars = spectrum and #spectrum.bars or 0
    local rows = {
        w = look.width,
        gap = 10,
        center = false,
        look.heading("Audio Visualizer"),
        look.group{
            w = look.width,
            ui.row{ w = look.width - 24, gap = 8,
                look.glyph{ name = "waveform", w = 16, h = 16, color = "secondaryForeground" },
                look.text{ text = "Spectrum access", size = 13, grow = 1 },
                look.text{ text = access, size = 13, color = if access == "granted" then "accent" else "secondaryForeground" } },
            ui.row{ w = look.width - 24, gap = 8,
                look.glyph{ name = "waveform.and.magnifyingglass", w = 16, h = 16, color = "secondaryForeground" },
                look.text{ text = "Bars from host", size = 13, grow = 1 },
                look.text{ text = tostring(bars), size = 13, color = "secondaryForeground" } },
            if spectrum and spectrum.bpm then ui.row{ w = look.width - 24, gap = 8,
                look.glyph{ name = "metronome", w = 16, h = 16, color = "secondaryForeground" },
                look.text{ text = "Tempo", size = 13, grow = 1 },
                look.text{ text = string.format("%.0f BPM", spectrum.bpm), size = 13, color = "secondaryForeground" } } else nil,
        },
        if access == "denied" then look.group{
            w = look.width,
            look.text{ text = "Allow System Audio Recording for OmniWM in System Settings > Privacy & Security to feed the visualizer.", size = 12, color = "secondaryForeground" },
        } else nil,
    }
    return look.panel(ctx, { w = look.width + 28, ui.column(rows) })
end

function trigger(ctx, event)
    if event.name == "toggle-av" then
        pcall(function()
            omniwm.store.set("avOn", event.value == "on")
        end)
    end
end
