-- SPDX-License-Identifier: GPL-2.0-only
-- Single-strip audio visualizer (rebuilt 2026-12-13).
-- Host-driven spectrum: ui.shape{spectrum=...} masked into ui.glass,
-- OmniWM feeds levels and springs each element; no polling or timers in Luau.
-- Flame mode (default): each band is a vertical-gradient rounded "tongue"
-- (hot yellow core at the base -> dark ember tip) over a bright core
-- tongue. Spectrum shapes must be rectangular (host rejects ellipse
-- masks), so the flame comes from the gradient, not the outline.
-- Flat mode: plain rounded bars in `color`. Toggle gate below:
-- on by default; `shell trigger … toggle-av` or `av_enabled = "0"` renders
-- a layout spacer instead of the strip.
-- Requires System Audio Recording permission for OmniWM (see popout).

local look = require("../lib/look")

local function num(ctx, name, default)
    local v = (ctx.data.settings or {})[name]
    if type(v) == "number" and v == v and math.abs(v) < math.huge then
        return v
    end
    return default
end

-- Fire palette, hottest (base of the flame) -> coldest (tip).
-- Hex only (no role names) so the look holds regardless of theme.
local FLAME_BASE = "#fef08a" -- near-white yellow: hot core
local FLAME_MID = "#f97316" -- orange
local FLAME_TIP = "#7f1d1d" -- dark ember red

-- One flame tongue: a vertical-gradient rounded rect whose base glows
-- `base` and tip fades to `tip`, masked by its own spectrum shape so the
-- host springs its height. The gradient is on the glass (paint), the
-- rounded rect is on the shape (mask) -- one shape per glass, as the
-- host requires. A deterministic lean (from the band index) makes the
-- tongues flicker sideways like flame instead of standing as columns.
-- Inset is low so quiet bands still show a sliver of the hot base
-- (the reference's ember base) instead of vanishing.
local function flameTongue(index, bars, w, h, gain, base, tip)
    return ui.glass{
        key = "av-tongue-" .. index, w = w, h = h,
        gradient = { from = base, to = tip, angle = 90 },
        backdrop = false, blend = 0,
        ui.shape{
            key = "av-tongue-" .. index .. "-shape",
            w = w, h = h, radius = w * 0.45, hit = false, rotate = math.sin(index * 1.7) * 6,
            spectrum = {
                band = (index - 0.5) / bars,
                taper = 1,
                gain = gain,
                inset = 2,
                threshold = 1,
                response = 0.276,
                bounce = 0.43,
            },
        },
    }
end

-- Hot core: a narrower, brighter tongue over the flame, drawn on top
-- (inserted after the main tongue in the cell stack). Same lean as its
-- tongue, so the core stays centred on the flame.
local function flameCore(index, bars, w, h, gain)
    return ui.glass{
        key = "av-core-" .. index, w = w, h = h,
        gradient = { from = "#fffbeb", to = FLAME_BASE, angle = 90 },
        backdrop = false, blend = 0,
        ui.shape{
            key = "av-core-" .. index .. "-shape",
            w = w, h = h, radius = w * 0.45, hit = false, rotate = math.sin(index * 1.7) * 6,
            spectrum = {
                band = (index - 0.5) / bars,
                taper = 1,
                gain = gain * 1.25,
                inset = 2,
                threshold = 1,
                response = 0.276,
                bounce = 0.43,
            },
        },
    }
end

-- Flat mode: the pre-flame rounded bar, unchanged behaviour.
local function flatBar(index, bars, w, h, gain, color)
    return ui.glass{
        key = "av-bar-" .. index, w = w, h = h,
        fill = color, backdrop = false, blend = 0,
        ui.shape{
            key = "av-bar-" .. index .. "-shape",
            w = w, h = h, radius = w * 0.45, hit = false,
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
    }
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
    local flame = (ctx.data.settings or {}).flame ~= false
    local color = (ctx.data.settings or {}).color
    if type(color) ~= "string" or color == "" then
        color = "accent"
    end

    local barHeight = ctx.data.bar.style.height or 32
    local areaH = if heightOpt > 0 then heightOpt else math.max(8, (barHeight - 8) * 0.72)
    local spread = fillWidth > 0
    local cellW = if spread then math.max(barWidth, fillWidth / bars) else barWidth + 2
    -- Tongues overlap their neighbours (wider than the cell), so the
    -- spectrum shapes merge into one continuous flame ridge instead of
    -- separated capsules. The core is most of the tongue, so the bright
    -- peaks merge into the mass too.
    local tongueW = if spread then math.max(6, cellW * 1.25) else math.max(6, barWidth + 4)

    local props = { onClick = ui.popout, help = "Audio Visualizer",
        gap = if spread then 0 else 2,
        align = "center", padX = 4, h = math.max(8, barHeight - 4) }
    if spread then
        props.w = fillWidth
    end
    for index = 1, bars do
        local cell = { key = "av-cell-" .. index, w = cellW, h = areaH, align = "bottom" }
        if flame then
            local t = (index - 0.5) / bars
            -- High bands burn hottest (yellow base); low bands stay orange.
            cell[#cell + 1] = flameTongue(index, bars, tongueW, areaH + 2, gain,
                if t > 0.5 then FLAME_BASE else FLAME_MID, FLAME_TIP)
            cell[#cell + 1] = flameCore(index, bars, math.max(3, math.floor(tongueW * 0.7 + 0.5)), areaH + 2, gain)
        else
            cell[#cell + 1] = flatBar(index, bars, barWidth, areaH + 2, gain, color)
        end
        props[#props + 1] = ui.stack(cell)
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
