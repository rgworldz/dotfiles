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

local STALE_AFTER = 45

-- Data comes from the `media_state` shell var published by poll.py (see
-- media-bar), not from ctx.data.media: the host media feed starts OmniWM's
-- Now Playing adapter, which aborts on non-finite MediaRemote numbers.
local function readState(ctx)
    local vars = ctx.data.vars
    local raw = vars and vars.media_state
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local ok, value = pcall(json.decode, raw)
    if not ok or type(value) ~= "table" then
        return nil
    end
    local now = ctx.data.seconds or os.time()
    local ts = tonumber(value.ts) or 0
    if ts <= 0 or now - ts > STALE_AFTER then
        return nil
    end
    return value
end

local function model(ctx, compact: boolean?)
    local s = readState(ctx)
    if not s or type(s.title) ~= "string" or s.title == "" then
        return nil
    end
    local playing = s.playing == true
    local repeatMode = s["repeat"]
    if repeatMode ~= "off" and repeatMode ~= "one" and repeatMode ~= "all" then
        repeatMode = nil
    end
    local artwork = s.artwork
    if type(artwork) ~= "string" or artwork == "" then
        artwork = nil
    end
    local shuffle = nil
    if type(s.shuffle) == "boolean" then
        shuffle = s.shuffle
    end
    local bundle = if type(s.bundle) == "string" then s.bundle else ""
    local app = if type(s.app) == "string" and s.app ~= "" then s.app else bundle
    local m = {
        title = s.title,
        artist = if type(s.artist) == "string" then s.artist else "",
        album = if type(s.album) == "string" then s.album else "",
        app = app,
        bundle = bundle,
        artwork = artwork,
        playing = playing,
        shuffle = shuffle,
        repeatMode = repeatMode,
        repeating = repeatMode == "one" or repeatMode == "all",
        playSymbol = if playing then "pause.fill" else "play.fill",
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
    local duration
    if s.live == true then
        duration = math.huge
    else
        local d = tonumber(s.duration)
        if d and d > 0 and d ~= math.huge and d == d then
            duration = d
        end
    end
    -- Livestreams report duration=inf (and often no isPlaying/elapsed).
    -- Treat non-finite duration as live: no slider/seek, show a LIVE row.
    local finiteDuration = duration and duration > 0 and duration ~= math.huge and duration == duration
    m.isLive = duration == math.huge
    local sampledAt = tonumber(s.sampledAt) or tonumber(s.ts) or (ctx.data.seconds or os.time())
    local rate = tonumber(s.rate)
    if not rate or rate ~= rate or rate == math.huge or rate == -math.huge then
        rate = if playing then 1 else 0
    end
    local elapsed = tonumber(s.elapsed)
    local position = if elapsed and elapsed == elapsed then elapsed else 0
    if playing and finiteDuration then
        position += math.max(0, (ctx.data.seconds or sampledAt) - sampledAt) * rate
    end
    m.position = math.max(0, position)
    if finiteDuration then
        m.position = math.min(m.position, duration)
    end
    if finiteDuration and elapsed ~= nil then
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
        help = "Open media app", onClick = function()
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
-- strip toggles via absolute shell trigger.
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
    omniwm.run("shell trigger audio-visualizer toggle-av " .. (if on then "on" else "off"))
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
        ui.text{ text = "Nothing is playing", size = 14, weight = "semibold",
            color = FOREGROUND },
        ui.text{ text = "Start playback in a media app", size = 12,
            color = SECONDARY } }
end

local function compact(ctx)
    local width = math.max(1, ctx.view.w or 330)
    local height = math.max(1, ctx.view.h or 34)
    local m = model(ctx, true)
    if not m then
        return ui.row{ w = width, h = height, gap = 8, align = "center", pad = 4,
            ui.symbol{ name = "music.note", size = 14, color = SECONDARY },
            ui.text{ text = "Nothing is playing", size = 12, color = SECONDARY,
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
