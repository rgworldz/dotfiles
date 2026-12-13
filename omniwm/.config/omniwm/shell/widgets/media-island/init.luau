-- SPDX-License-Identifier: GPL-2.0-only
-- Media island root: focus ribbon plus a Now Playing capsule.

local MOTION = { response = 0.34, bounce = 0.14 }
local CONTENT_MOTION = { response = 0.30, bounce = 0.08 }
local IDLE_SECONDS = 2.6
local TILE = 46
local GAP = 10
local FOREGROUND = "#f6f6f7"
local SECONDARY = "#a7a9b2"
local PANEL = "#08090b"
local MEDIA_WIDTH = 344
local MEDIA_PANEL_WIDTH = 440
local MEDIA_PANEL_HEIGHT = 204

-- No global interval: duskline hides the island (showIsland=false), so a 1s
-- tick re-rendered an empty box forever. Elapsed time now refreshes on
-- media/state events only.

local function cancel(state)
    if state.timer then
        state.timer:cancel()
        state.timer = nil
    end
end

local function collapse(ctx)
    cancel(ctx.state)
    ctx.state.view = nil
    ctx.state.hoverExpanded = nil
end

local function focusRibbonEnabled(ctx): boolean
    return (ctx.data.settings or {}).showFocusRibbon ~= false
end

local function expand(ctx)
    local state = ctx.state
    if not focusRibbonEnabled(ctx) then
        return
    end
    cancel(state)
    if state.view == "media" then
        return
    end
    state.view = "ribbon"
    if state.hovered then
        return
    end
    local timer, err = omniwm.after(IDLE_SECONDS, function()
        state.timer = nil
        if state.view == "ribbon" then
            state.view = nil
        end
    end)
    state.timer = timer
    if not timer then
        omniwm.log("Media Island could not schedule collapse: " .. tostring(err))
    end
end

local function hover(ctx, event)
    local state = ctx.state
    if event.phase == "began" then
        state.hovered = true
        if state.view == "ribbon" then
            cancel(state)
        elseif state.view == nil then
            state.view = "media"
            state.hoverExpanded = true
        end
    elseif event.phase == "ended" then
        state.hovered = false
        if state.view == "ribbon" then
            expand(ctx)
        elseif state.view == "media" and state.hoverExpanded then
            collapse(ctx)
        end
    end
end

local function toggleRibbon(ctx)
    if ctx.state.view == "ribbon" then
        collapse(ctx)
    else
        expand(ctx)
    end
end

local function toggleMedia(ctx)
    cancel(ctx.state)
    ctx.state.hovered = false
    ctx.state.hoverExpanded = false
    ctx.state.view = if ctx.state.view == "media" then nil else "media"
end

local function reconcile(ctx, navigation)
    local state = ctx.state
    if state.workspace == nil then
        state.workspace = navigation.workspace
        state.focused = navigation.focused
        return
    end
    if state.workspace ~= navigation.workspace then
        state.workspace = navigation.workspace
        state.focused = navigation.focused
        expand(ctx)
    elseif navigation.focused ~= nil and state.focused ~= navigation.focused then
        state.focused = navigation.focused
        if navigation.layout == "niri" then
            expand(ctx)
        end
    end
end

local function outline(width: number, height: number, radius: number): string
    local r = math.min(radius, width / 2, height)
    return string.format("M0 0 H%.2f V%.2f Q%.2f %.2f %.2f %.2f H%.2f Q0 %.2f 0 %.2f Z",
        width, height - r, width, height, width - r, height, r, height, height - r)
end

local function focused(ctx, navigation)
    local id = navigation.focused or ctx.state.focused
    local selected, index, columns = nil, 0, 0
    for position, window in navigation.windows do
        columns = math.max(columns, window.column)
        if window.id == id then
            selected = window
            index = position
        end
    end
    local position = if selected and navigation.layout == "niri" and selected.column > 0
        then tostring(selected.column) .. "/" .. tostring(columns)
        elseif selected then tostring(index) .. "/" .. tostring(#navigation.windows)
        else tostring(#navigation.windows)
    return selected, index, position
end

local function context(navigation, selected, position: string, width: number, height: number, notch, left: number)
    local leftWidth = if notch then math.max(0, notch.x - left - 24) else math.max(0, width - 108)
    local rightX = if notch then math.clamp(notch.x + notch.w - left + 12, 0, width) else math.max(0, width - 88)
    local rightWidth = math.max(0, width - rightX - 12)
    local tree = { key = "context", w = width, h = height, align = "top", onClick = toggleRibbon }
    if leftWidth >= 20 then
        local label = { key = "app", w = leftWidth, h = height, gap = 6, align = "topLeading", dx = 12,
            if selected then ui.icon{ key = "icon", app = selected.bundle, w = 20, h = 20,
                placeholder = "app.dashed" }
                else ui.symbol{ key = "icon", name = "rectangle.3.group", w = 20, h = 20, color = FOREGROUND } }
        if leftWidth > 36 then
            label[#label + 1] = ui.text{ key = "name", text = if selected then selected.name else navigation.name,
                size = 12, color = FOREGROUND, maxWidth = leftWidth - 26 }
        end
        tree[#tree + 1] = ui.row(label)
    end
    if rightWidth > 0 then
        tree[#tree + 1] = ui.stack{ key = "workspace", w = rightWidth, h = height, align = "topLeading", dx = rightX,
            ui.text{ text = navigation.name .. " · " .. position, size = 11, color = SECONDARY,
                maxWidth = rightWidth } }
    end
    return ui.stack(tree)
end

local function ribbon(ctx, navigation, selected, index: number, width: number, height: number, top: number)
    local viewportWidth = math.max(1, width - 32)
    local viewportHeight = math.max(0, math.min(54, height - top - 36))
    local count = #navigation.windows
    local extent = count * TILE + math.max(0, count - 1) * GAP
    local offset = if extent <= viewportWidth then (viewportWidth - extent) / 2
        else math.clamp(viewportWidth / 2 - (math.max(1, index) - 1) * (TILE + GAP) - TILE / 2,
            viewportWidth - extent, 0)
    local track = { key = "track", w = extent, h = viewportHeight, gap = GAP, align = "topLeading", dx = offset,
        animate = CONTENT_MOTION }
    for _, window in navigation.windows do
        local active = selected and selected.id == window.id
        local title = if window.title and window.title ~= "" then window.name .. " — " .. window.title else window.name
        track[#track + 1] = ui.stack{ key = window.id, w = TILE, h = TILE, radius = 13,
            fill = if active then "#ffffff17" else nil, hover = "#ffffff20", help = title, animate = CONTENT_MOTION,
            onClick = function(next)
                omniwm.run("window focus " .. window.id)
                expand(next)
            end,
            ui.icon{ key = "icon", app = window.bundle, w = 30, h = 30, placeholder = "app.dashed",
                dy = if active then -2 else 0, animate = CONTENT_MOTION },
            if active then ui.box{ key = "selected", w = 3, h = 3, radius = 1.5, fill = FOREGROUND,
                align = "bottom", dy = -2 } else nil }
    end
    local caption = selected and selected.title
    if not caption or caption == "" then
        caption = if selected then selected.name
            elseif count == 0 then omniwm.l10n("No windows") else navigation.name
    end
    return ui.column{ key = "ribbon", w = viewportWidth, gap = 7, align = "top", dy = top + 6,
        appear = { opacity = 0, dy = -8, animate = CONTENT_MOTION },
        exit = { opacity = 0, dy = -8, animate = 0.14 },
        ui.stack{ key = "viewport", w = viewportWidth, h = viewportHeight,
            ui.path{ key = "clip", w = viewportWidth, h = viewportHeight, viewBox = { 0, 0, 1, 1 },
                d = "M0 0 H1 V1 H0 Z", mask = true }, ui.row(track) },
        ui.stack{ key = "caption", w = viewportWidth, h = 16,
            ui.text{ key = "title", text = caption, size = 12, color = FOREGROUND,
                maxWidth = viewportWidth } } }
end

function render(ctx)
    local settings = ctx.data.settings or {}
    if settings.showIsland == false then
        collapse(ctx)
        ctx.state.workspace = nil
        ctx.state.focused = nil
        ctx.state.hovered = false
        return ui.box{ w = 0, h = 0 }
    end
    if settings.showFocusRibbon == false and ctx.state.view == "ribbon" then
        collapse(ctx)
    end

    local island = ctx.data.island
    if not island then
        collapse(ctx)
        ctx.state.workspace = nil
        ctx.state.focused = nil
        ctx.state.hovered = false
        return ui.box{ w = 0, h = 0 }
    end

    local navigation = island.navigation
    if navigation then
        reconcile(ctx, navigation)
    else
        ctx.state.hovered = false
    end

    local availableWidth = math.max(1, island.size.w)
    local availableHeight = math.max(1, island.size.h)
    local notch = island.notch
    local compactWidth = math.min(availableWidth, if notch then math.max(256, notch.w + 220) else 256)
    local compactHeight = math.min(availableHeight, math.max(36, notch and notch.h or 0))
    local view = ctx.state.view

    local width = if view == "ribbon" then math.min(availableWidth, math.max(450, compactWidth))
        elseif view == "media" then math.min(availableWidth, MEDIA_PANEL_WIDTH)
        else math.min(availableWidth, math.max(compactWidth, MEDIA_WIDTH))
    local height = if view == "ribbon" then math.min(availableHeight, compactHeight + 94)
        elseif view == "media" then math.min(availableHeight, math.max(compactHeight, 36) + MEDIA_PANEL_HEIGHT)
        else compactHeight
    local center = math.clamp(if notch then notch.x + notch.w / 2 else availableWidth / 2,
        width / 2, availableWidth - width / 2)

    local panel = { key = "island", w = width, h = height, align = "top", dx = center - availableWidth / 2,
        fill = PANEL, animate = MOTION, onHover = hover,
        onOutsidePress = if view ~= nil then collapse else nil,
        focusable = true, focusRing = false, keys = { "escape" },
        onKey = function(next, event)
            if event.key == "escape" then
                collapse(next)
            end
        end,
        ui.path{ key = "shape", w = width, h = height, viewBox = { 0, 0, width, height }, mask = true,
            d = outline(width, height, if view == nil then 18 else 26), animate = MOTION } }

    if view == "ribbon" and navigation then
        local selected, index, position = focused(ctx, navigation)
        panel[#panel + 1] = context(navigation, selected, position, compactWidth, compactHeight, notch,
            center - compactWidth / 2)
        panel[#panel + 1] = ribbon(ctx, navigation, selected, index, width, height, compactHeight)
    elseif view == "media" then
        panel[#panel + 1] = ui.box{ key = "media-panel", w = width, h = height, pad = 16, align = "top",
            ui.component{ id = "music", view = "expanded", w = math.max(1, width - 32),
                h = math.max(1, height - 32) } }
    else
        panel[#panel + 1] = ui.box{ key = "media-compact", w = width, h = height, pad = 3, align = "top",
            onClick = toggleMedia,
            ui.component{ id = "music", view = "compact", w = math.max(1, width - 6),
                h = math.max(1, height - 6) } }
    end

    return ui.stack{ w = availableWidth, h = availableHeight, ui.stack(panel) }
end
