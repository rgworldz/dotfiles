-- SPDX-License-Identifier: GPL-2.0-only
-- Now Playing island component

local FOREGROUND = "foreground"
local SECONDARY = "secondaryForeground"

local function clock(seconds: number): string
    if seconds ~= seconds or seconds == math.huge then
        return "--:--"
    end
    local total = math.max(0, math.floor(seconds))
    local hours, minutes, rest = total // 3600, total % 3600 // 60, total % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, rest)
    end
    return string.format("%d:%02d", minutes, rest)
end

local function fallback(ctx)
    -- Published as shell vars by omniwm-media-fallback.sh (launchd, 30s)
    -- when the host media feed is empty (adapter stops on livestream
    -- duration=inf metadata). Luau sandbox has no io/os.getenv, hence vars.
    local vars = ctx.data.vars or {}
    local title = vars.media_fb_title
    if not title or title == "" then
        return nil
    end
    if os.time() - (tonumber(vars.media_fb_ts or "0") or 0) > 300 then
        return nil
    end
    return {
        title = title,
        artist = vars.media_fb_artist or "",
        app = vars.media_fb_app or "",
        bundle = vars.media_fb_bundle or "",
        playing = vars.media_fb_playing or "0",
        live = vars.media_fb_live or "0",
    }
end

local function model(ctx, compact: boolean?)
    local playing = ctx.data.media
    local fb = nil
    if not playing or playing.title == "" then
        fb = fallback(ctx)
        if not fb then
            return nil
        end
        playing = {
            title = fb.title,
            artist = fb.artist or "",
            album = "",
            app = fb.app or "",
            bundle = fb.bundle or "",
            artwork = nil,
            playing = fb.playing == "1",
            shuffle = nil,
            repeatMode = nil,
            duration = nil,
            elapsed = nil,
            rate = 1,
            sampledAt = ctx.data.seconds,
        }
    end
    local repeatMode = playing.repeatMode
    local m = {
        title = playing.title,
        artist = playing.artist,
        album = playing.album,
        app = if playing.app ~= "" then playing.app else playing.bundle,
        bundle = playing.bundle,
        artwork = playing.artwork,
        playing = playing.playing,
        shuffle = playing.shuffle,
        repeatMode = repeatMode,
        repeating = repeatMode == "one" or repeatMode == "all",
        playSymbol = if playing.playing then "pause.fill" else "play.fill",
        repeatSymbol = if repeatMode == "one" then "repeat.1" else "repeat",
        toggle = "media toggle",
        previous = "media previous",
        next = "media next",
        open = "media open",
        shuffleCommand = "media shuffle",
        repeatCommand = "media repeat",
    }
    if compact then
        return m
    end
    local duration = playing.duration
    -- Livestreams report duration=inf (and often no isPlaying/elapsed).
    -- Treat non-finite duration as live: no slider/seek, show a LIVE row.
    local finiteDuration = duration and duration > 0 and duration ~= math.huge and duration == duration
    m.isLive = duration == math.huge or (fb ~= nil and fb.live == "1")
    local position = playing.elapsed or 0
    if playing.playing and finiteDuration then
        position += math.max(0, ctx.data.seconds - playing.sampledAt) * playing.rate
    end
    m.position = math.max(0, position)
    if finiteDuration then
        m.position = math.min(m.position, duration)
    end
    if finiteDuration and playing.elapsed ~= nil then
        m.duration = duration
        m.fraction = m.position / duration
        m.elapsedText = clock(m.position)
        m.durationText = clock(duration)
        m.seek = function(_, event)
            if event.value and event.phase == "ended" then
                omniwm.run(string.format("media seek %.1f", event.value * duration))
            end
        end
    end
    return m
end

local function cover(m, size: number, radius: number, action: string?)
    local key = "cover:" .. tostring(m.bundle or "") .. ":" .. tostring(m.title or "")
        .. ":" .. tostring(m.artist or "")
    local artwork
    if m.artwork then
        artwork = ui.image{ key = key, image = m.artwork, w = size, h = size, radius = radius }
    else
        artwork = ui.stack{ key = key, w = size, h = size, radius = radius, fill = "foreground/0.08",
            ui.icon{ app = m.bundle, w = size * 0.52, h = size * 0.52, placeholder = "music.note" } }
    end
    if not action then
        return artwork
    end
    return ui.stack{ key = key, w = size, h = size, radius = radius, hover = "foreground/0.08",
        help = omniwm.l10n("Open media app"), onClick = function()
            omniwm.run(action)
        end, artwork }
end

local function control(name: string, action, options)
    options = options or {}
    local size = options.size or 14
    local box = options.box or 30
    local props = { w = box, h = box, radius = box / 2, align = "center",
        hover = "foreground/0.10",
        help = options.help,
        onClick = if type(action) == "function" then action else function()
            omniwm.run(action)
        end }
    if options.primary then
        props.fill = "foreground/0.12"
    end
    local color = if options.active then "accent"
        elseif options.muted then SECONDARY
        else FOREGROUND
    props[#props + 1] = ui.symbol{ name = name, size = size, weight = "semibold", color = color }
    return ui.stack(props)
end

-- Audio visualizer on/off: button state tracked here for the icon; the
-- strips themselves toggle via shell trigger (see av-bars toggle).
local function visualizerOn(ctx): boolean
    if ctx and ctx.data.vars and ctx.data.vars.av_enabled == "0" then
        return false
    end
    local ok, stored = pcall(function()
        return omniwm.store.get("avEnabled")
    end)
    return not (ok and stored == false)
end

local function toggleVisualizer(ctx)
    local on = not visualizerOn(ctx)
    pcall(function()
        omniwm.store.set("avEnabled", on)
    end)
    local value = if on then "on" else "off"
    omniwm.run("shell trigger audio-visualizer toggle-av " .. value)
    omniwm.run("shell trigger audio-visualizer-left toggle-av " .. value)
end

local function subtitle(m)
    if m.artist and m.artist ~= "" then
        return m.artist
    end
    if m.album and m.album ~= "" then
        return m.album
    end
    return m.app
end

local function empty(width: number, height: number)
    return ui.column{ w = width, h = height, gap = 8, align = "center", center = true,
        ui.symbol{ name = "music.note", size = 30, color = SECONDARY },
        ui.text{ text = omniwm.l10n("Nothing is playing"), size = 14, weight = "semibold",
            color = FOREGROUND },
        ui.text{ text = omniwm.l10n("Start playback in a media app"), size = 12,
            color = SECONDARY } }
end

local function compact(ctx)
    local width = math.max(1, ctx.view.w or 330)
    local height = math.max(1, ctx.view.h or 34)
    local m = model(ctx, true)
    if not m then
        return ui.row{ w = width, h = height, gap = 8, align = "center", pad = 4,
            ui.symbol{ name = "music.note", size = 14, color = SECONDARY },
            ui.text{ text = omniwm.l10n("Nothing is playing"), size = 12, color = SECONDARY,
                maxWidth = width - 40 } }
    end
    return ui.row{ w = width, h = height, gap = 8, align = "center", pad = 4,
        cover(m, 26, 6),
        ui.column{ gap = 0, center = false, grow = 1,
            ui.text{ text = m.title, size = 12, weight = "semibold", color = FOREGROUND,
                maxWidth = math.max(1, width - 150), lines = 1 },
            ui.text{ text = subtitle(m), size = 10, color = SECONDARY,
                maxWidth = math.max(1, width - 150), lines = 1 } },
        ui.row{ gap = 0, align = "center",
            control("backward.fill", m.previous, { size = 12, box = 26, muted = true }),
            control(m.playSymbol, m.toggle, { size = 15, box = 30, primary = true }),
            control("forward.fill", m.next, { size = 12, box = 26, muted = true }) } }
end

local function expanded(ctx)
    local width = math.max(1, ctx.view.w or 408)
    local height = math.max(1, ctx.view.h or 220)
    local m = model(ctx, false)
    if not m then
        return empty(width, height)
    end
    local textWidth = math.max(1, width - 88)
    local rows = { w = width, gap = 14, align = "top",
        ui.row{ w = width, gap = 14, align = "center",
            cover(m, 72, 14, m.open),
            ui.column{ gap = 3, center = false, grow = 1,
                ui.text{ text = m.title, size = 16, weight = "semibold", color = FOREGROUND,
                    maxWidth = textWidth, lines = 2 },
                ui.text{ text = subtitle(m), size = 13, color = SECONDARY,
                    maxWidth = textWidth, lines = 1 },
                if m.album and m.album ~= "" then ui.text{ text = m.album, size = 10, color = SECONDARY,
                    maxWidth = textWidth, lines = 1 } else nil } } }
    if m.isLive then
        rows[#rows + 1] = ui.row{ w = width, gap = 6, align = "center",
            ui.text{ text = "● LIVE", size = 11, weight = "semibold", color = "red" } }
    elseif m.duration then
        rows[#rows + 1] = ui.column{ w = width, gap = 4,
            ui.slider{ w = width, h = 12, value = m.fraction, color = "accent", onChange = m.seek },
            ui.row{ w = width,
                ui.text{ text = m.elapsedText, size = 10, color = SECONDARY },
                ui.box{ grow = 1 },
                ui.text{ text = m.durationText, size = 10, color = SECONDARY } } }
    end
    local controls = { w = width, gap = 8, align = "center", ui.box{ grow = 1 } }
    local avOn = visualizerOn(ctx)
    controls[#controls + 1] = control("waveform", toggleVisualizer, { size = 14, box = 30,
        active = avOn, muted = not avOn,
        help = if avOn then "Audio visualizer on — tap to turn off" else "Audio visualizer off — tap to turn on" })
    if m.shuffle ~= nil then
        controls[#controls + 1] = control("shuffle", m.shuffleCommand,
            { size = 14, box = 30, muted = not m.shuffle, active = m.shuffle })
    end
    controls[#controls + 1] = control("backward.fill", m.previous, { size = 16, box = 34 })
    controls[#controls + 1] = control(m.playSymbol, m.toggle, { size = 18, box = 42, primary = true })
    controls[#controls + 1] = control("forward.fill", m.next, { size = 16, box = 34 })
    if m.repeatMode ~= nil then
        controls[#controls + 1] = control(m.repeatSymbol, m.repeatCommand,
            { size = 14, box = 30, muted = not m.repeating, active = m.repeating })
    end
    controls[#controls + 1] = ui.box{ grow = 1 }
    rows[#rows + 1] = ui.row(controls)
    return ui.column(rows)
end

return {
    views = {
        compact = compact,
        expanded = expanded,
    },
    activity = function(ctx)
        local m = model(ctx, true)
        -- Livestreams often omit isPlaying, so host reports playing=false
        -- even while streaming. Any titled media is island-worthy at 50;
        -- gating on `playing` made live streams (YouTube/Kick) invisible.
        return { priority = if m then 50 else 2, label = if m then m.title else nil }
    end,
}
