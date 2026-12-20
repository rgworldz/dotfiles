-- SPDX-License-Identifier: GPL-2.0-only
-- Bar transport controls (previous / play-pause / next + title), placed in
-- trailing beside caffeinated. The managed `media` widget shows only a
-- glyph + title; this fork adds inline buttons. No media -> zero width.
-- Self-contained (no default/lib/media require: resolver rejects paths
-- escaping widgets/).

local look = require("../lib/look")

local STALE_AFTER = 45

-- Data comes from the `media_state` shell var published by poll.py, not from
-- ctx.data.media: reading the host media feed starts OmniWM's Now Playing
-- adapter, which aborts on non-finite MediaRemote numbers (inf duration on
-- livestreams). poll.py sanitises them before JSON.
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

local function model(ctx)
    local s = readState(ctx)
    if not s or type(s.title) ~= "string" or s.title == "" then
        return nil
    end
    local playing = s.playing == true
    local artwork = s.artwork
    if type(artwork) ~= "string" or artwork == "" then
        artwork = nil
    end
    return {
        title = s.title,
        app = if type(s.app) == "string" then s.app else "",
        artist = if type(s.artist) == "string" then s.artist else "",
        album = if type(s.album) == "string" then s.album else "",
        artwork = artwork,
        bundle = if type(s.bundle) == "string" then s.bundle else "",
        playing = playing,
        playSymbol = if playing then "pause.fill" else "play.fill",
        toggle = "media toggle",
        previous = "media previous",
        next = "media next",
        open = "media open",
    }
end

local function button(key, name, action, size, primary)
    local box = if primary then 24 else 20
    -- String onClick (host-dispatched, as shipped widgets use): function
    -- handlers calling omniwm.run("media …") are unreliable in popouts.
    return ui.stack{ key = key, w = box * size, h = box * size, radius = box * size / 2, align = "center",
        hover = "foreground/0.10",
        onClick = action,
        ui.symbol{ key = key .. "-glyph", name = name, size = 13 * size, color = "foreground" } }
end

local function barRender(ctx, m)
    local scale = look.scale(ctx)
    if ctx.data.bar.style.vertical then
        return ui.column{ gap = 2,
            button("prev", "backward.fill", m.previous, scale, false),
            button("play", m.playSymbol, m.toggle, scale, true),
            button("next", "forward.fill", m.next, scale, false) }
    end
    -- Container opens the popout (title area); transport buttons handle
    -- their own clicks (deepest hit wins, as in the managed media widget).
    -- Fixed-width title slot: the bar shrink-wraps, so a variable-width
    -- title would resize/re-center the whole bar on every track change.
    local title = ui.stack{ key = "title", w = 104 * scale, align = "leading", help = m.title,
        look.text{ key = "title-text", text = m.title, size = 13 * scale, maxWidth = 100 * scale } }
    return look.bar(ctx, { onClick = ui.popout, help = m.title, gap = scale,
        button("prev", "backward.fill", m.previous, scale, false),
        button("play", m.playSymbol, m.toggle, scale, true),
        button("next", "forward.fill", m.next, scale, false),
        title })
end

function render(ctx)
    local m = model(ctx)
    if m then
        ctx.state.lastModel = m
        ctx.state.lastSeen = ctx.data.seconds or os.time()
        return barRender(ctx, m)
    end
    -- Between tracks the host feed is briefly empty; collapsing to zero
    -- width would shrink/re-center the whole shrink-wrapped bar (visible
    -- refresh). Keep showing the last track for a short grace period.
    local stale = ctx.state.lastModel
    local now = ctx.data.seconds or os.time()
    if stale and now - (ctx.state.lastSeen or 0) <= 3 then
        return barRender(ctx, stale)
    end
    ctx.state.lastModel = nil
    return ui.box{ w = 0, h = 0 }
end

-- Visualizer toggle: mirror store here, flip the strip via absolute
-- shell trigger (on by default; see audio-visualizer gate).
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

-- Clicking the thumbnail focuses the media app's window (scoring by
-- focused state + title match). Tab-level activation inside the browser
-- window isn't reachable: bar-popout omniwm.run() rejects shell strings.

local function coreTitle(title)
    local t = (title or ""):gsub("^%(%d+%)%s*", "")
    t = t:gsub("%s*%-%s*YouTube Music$", ""):gsub("%s*%-%s*YouTube$", "")
    return t
end

local function findMediaWindow(ctx, m)
    local best, bestScore = nil, -1
    for _, ws in ipairs(ctx.data.bar.workspaces or {}) do
        for _, item in ipairs(ws.windows or {}) do
            if item.bundle == m.bundle then
                for _, win in ipairs(item.windows or {}) do
                    local score = if win.focused then 2 else 0
                    local wt = (win.title or ""):gsub("^%(%d+%)%s*", "")
                    local core = coreTitle(m.title)
                    if core ~= "" and wt ~= "" and (wt == core or wt:find(core, 1, true) or core:find(wt, 1, true)) then
                        score = score + 4
                    end
                    if score > bestScore then
                        best, bestScore = win, score
                    end
                end
            end
        end
    end
    return best
end

-- Mute command + state for the playing app, from the host audio feed
-- the volume widget uses (ctx.data.audioApps). The host exposes no
-- per-tab mute, so this mutes the whole app (e.g. Helium), not just
-- the YouTube tab; falls back to the bundle id when the feed has no
-- entry for the app.
local function appMute(ctx, bundle)
    local apps = ctx.data.audioApps
    if type(apps) == "table" then
        for _, entry in ipairs(apps.apps or {}) do
            if entry.id == bundle then
                return { command = "volume app " .. bundle .. " mute",
                    muted = entry.muted == true }
            end
        end
    end
    return { command = "volume app " .. bundle .. " mute", muted = false }
end

function popout(ctx)
    local m = model(ctx)
    if not m then
        return look.panel(ctx, { w = look.width + 28,
            look.heading("Media"),
            look.group{ w = look.width,
                look.text{ text = "Nothing is playing", size = 13, color = "secondaryForeground" } } })
    end
    local subtitle = if m.artist and m.artist ~= "" then m.artist else m.album
    local coverArt = if m.artwork then ui.image{ image = m.artwork, w = 72, h = 72, radius = 12 }
        else ui.stack{ w = 72, h = 72, radius = 12, fill = "foreground/0.08", align = "center",
            ui.icon{ app = m.bundle, w = 40, h = 40, placeholder = "music.note" } }
    -- Bare string onClick (host-dispatched, as shipped widgets use for
    -- `window focus …`): omniwm.run() in this context rejects both bare
    -- and omniwmctl-prefixed window-focus forms and fails the widget.
    local target = findMediaWindow(ctx, m)
    local coverClick = if target then "window focus " .. target.id else "media open"
    local cover = ui.stack{ key = "cover", w = 72, h = 72, radius = 12, hover = "foreground/0.10",
        help = "Open media app",
        onClick = coverClick,
        coverArt }
    local avOn = visualizerOn(ctx)
    local avButton = ui.stack{ w = 36, h = 36, radius = 18, align = "center",
        fill = if avOn then "foreground/0.12" else nil, hover = "foreground/0.10",
        help = if avOn then "Audio visualizer on — tap to turn off" else "Audio visualizer off — tap to turn on",
        onClick = function()
            toggleVisualizer(ctx)
        end,
        ui.symbol{ name = "waveform", size = 15,
            color = if avOn then "accent" else "secondaryForeground" } }
    local muteButton = nil
    if m.bundle ~= "" then
        local app = appMute(ctx, m.bundle)
        local muted = app.muted
        local label = if m.app ~= "" then m.app else "this app"
        muteButton = ui.stack{ w = 36, h = 36, radius = 18, align = "center",
            fill = if muted then "foreground/0.12" else nil, hover = "foreground/0.10",
            help = if muted then "Unmute " .. label else "Mute " .. label,
            onClick = app.command,
            ui.symbol{ name = if muted then "speaker.slash" else "speaker.wave.2", size = 15,
                color = if muted then "secondaryForeground" else "foreground" } }
    end
    return look.panel(ctx, { w = look.width + 28,
        look.heading("Media"),
        look.group{ w = look.width,
            ui.row{ w = look.width - 24, gap = 12, align = "center",
                cover,
                ui.column{ gap = 3, center = false, grow = 1,
                    look.text{ text = m.title, size = 15, weight = "semibold", maxWidth = look.width - 108 },
                    if subtitle and subtitle ~= "" then look.text{ text = subtitle, size = 12, color = "secondaryForeground", maxWidth = look.width - 108 } else nil } } },
        ui.stack{ w = look.width, align = "center",
            ui.row{ gap = 8, align = "center",
                button("prev", "backward.fill", m.previous, 1.2, false),
                button("play", m.playSymbol, m.toggle, 1.2, true),
                button("next", "forward.fill", m.next, 1.2, false),
                avButton } } })
                avButton, if muteButton then muteButton else nil } } })
end
