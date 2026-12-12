-- SPDX-License-Identifier: GPL-2.0-only
-- Audio visualizer: host-driven spectrum bars (ui.shape{spectrum=...} masked
-- into ui.glass), so Luau never polls — OmniWM feeds levels and springs
-- each bar itself.
--
-- Bar widget used in leading (audio-visualizer-left, reversed bands) and
-- trailing (audio-visualizer) slots; see widgets/audio-visualizer/README.md.
-- Mirrors the proven Vitreus visualiser parameters (spike spring, inset,
-- threshold). ui.shape has no fill: it is the glass mask, colour from glass.

local look = require("./look")

local SPIKE = { response = 0.276, bounce = 0.43 }

local function finite(value, default)
    return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else default
end

local function setting(ctx, name)
    local value = (ctx.data.settings or {})[name]
    if value == nil and ctx.select then
        local ok, selected = pcall(ctx.select, "settings", name)
        if ok then
            value = selected
        end
    end
    return value
end

local function options(ctx)
    local color = setting(ctx, "color")
    return {
        enabled = setting(ctx, "active") ~= false and (ctx.data.vars or {}).av_enabled ~= "0"
            and omniwm.store.get("avOn") ~= false,
        fill = setting(ctx, "fill") == true,
        reverse = setting(ctx, "reverse") == true,
        shift = finite(setting(ctx, "shift"), 0),
        fillWidth = math.clamp(finite(setting(ctx, "fillWidth"), 0), 0, 4000),
        bars = math.clamp(math.floor(finite(setting(ctx, "bars"), 16) + 0.5), 3, 96),
        height = math.clamp(finite(setting(ctx, "height"), 0), 0, 400),
        barWidth = math.clamp(finite(setting(ctx, "barWidth"), 3), 1, 16),
        gap = math.clamp(finite(setting(ctx, "gap"), 2), 0, 12),
        color = if type(color) == "string" and color ~= "" then color else "accent",
        gain = math.clamp(finite(setting(ctx, "sensitivity"), 1), 0.3, 3),
        mirrored = setting(ctx, "mirrored") == true,
        hideSilent = setting(ctx, "hideWhenSilent") == true,
    }
end

local function silent(ctx)
    local spectrum = ctx.data.spectrum
    if not spectrum then
        return false
    end
    if spectrum.access == "denied" then
        return true
    end
    if #spectrum.bars == 0 then
        return false
    end
    local peak = 0
    for _, value in spectrum.bars do
        peak = math.max(peak, value)
    end
    return peak < 0.01
end

local function spec(o, index, count)
    local band = (index - 0.5) / count
    return {
        band = if o.reverse then 1 - band else band,
        gain = o.gain,
        taper = 1,
        inset = 4,
        threshold = 1,
        response = SPIKE.response,
        bounce = SPIKE.bounce,
    }
end

-- One bar: a glass sliver masked by a spectrum shape. Caller positions the
-- returned props table (dx/dy/rotate/align) before handing it to ui.glass.
local function barProps(o, key, index, count, width, length)
    return {
        key = key,
        w = width,
        h = length,
        fill = o.color,
        backdrop = false,
        blend = 0,
        ui.shape{
            key = key .. "-shape",
            w = width,
            h = length,
            radius = width * 0.45,
            hit = false,
            spectrum = spec(o, index, count),
        },
    }
end

local function barRender(ctx, o)
    local vertical = ctx.data.bar.style.vertical
    local barHeight = finite(ctx.data.bar.style.height, 32)
    local autoH = math.max(8, (barHeight - 8) * 0.72)
    local areaH = if o.height > 0 then o.height else autoH
    -- No look.bar capsule: bars sit directly on the bar surface.
    local spread = o.fill and o.fillWidth > 0 and not vertical
    local props = { onClick = ui.popout, help = "Audio Visualizer",
        gap = if spread then 0 else o.gap,
        align = "center", padX = 4, h = math.max(8, barHeight - 4) }
    if o.fill and o.fillWidth > 0 and not vertical then
        props.w = o.fillWidth
    end
    -- Spread bars across the full strip width (fillWidth) instead of
    -- packing them at intrinsic pitch in the left part of the box.
    local cellW = if o.fill and o.fillWidth > 0 and not vertical
        then math.max(o.barWidth, o.fillWidth / o.bars) else o.barWidth
    for index = 1, o.bars do
        local cell
        if vertical then
            local gp = barProps(o, "av-bar-" .. index, index, o.bars, areaH + 2, o.barWidth)
            gp.rotate = 90
            cell = ui.stack{ key = "av-cell-" .. index, w = areaH, h = o.barWidth, align = "leading", ui.glass(gp) }
        elseif o.mirrored then
            local gp = barProps(o, "av-bar-" .. index, index, o.bars, o.barWidth, areaH)
            gp.dx = o.shift
            cell = ui.stack{ key = "av-cell-" .. index, w = cellW, h = areaH, align = "center", ui.glass(gp) }
        else
            local gp = barProps(o, "av-bar-" .. index, index, o.bars, o.barWidth, areaH + 2)
            gp.dx = o.shift
            cell = ui.stack{ key = "av-cell-" .. index, w = cellW, h = areaH, align = "bottom", ui.glass(gp) }
        end
        props[#props + 1] = cell
    end
    if vertical then
        return ui.column(props)
    end
    return ui.row(props)
end

function render(ctx)
    local o = options(ctx)
    if not o.enabled then
        return ui.box{ w = 0, h = 0 }
    end
    if o.hideSilent and silent(ctx) then
        return ui.box{ w = 0, h = 0 }
    end
    return barRender(ctx, o)
end

function popout(ctx)
    local spectrum = ctx.data.spectrum
    local access = spectrum and spectrum.access or "unknown"
    local bars = spectrum and #spectrum.bars or 0
    local rows = {
        w = look.width,
        gap = 10,
        center = false,
        look.heading(omniwm.l10n("Audio Visualizer")),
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
            look.text{ text = omniwm.l10n("Allow System Audio Recording for OmniWM in System Settings > Privacy & Security to feed the visualizer."), size = 12, color = "secondaryForeground" },
        } else nil,
    }
    return look.panel(ctx, { w = look.width + 28, ui.column(rows) })
end

-- Invoked from each wrapper widget's trigger() with an absolute target
-- (shell trigger <widget> toggle-av on|off), so both strips and the
-- button icon converge instead of flipping relative to possibly-stale state.
local function toggle(ctx, on)
    pcall(function()
        omniwm.store.set("avOn", on == true)
    end)
end

return { render = render, popout = popout, toggle = toggle }
