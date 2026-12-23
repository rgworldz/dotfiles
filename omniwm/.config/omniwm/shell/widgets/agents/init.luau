-- SPDX-License-Identifier: GPL-2.0-only
-- Agent harness tracker, modelled on Omarchy's agents panel: poll.py
-- collectors write one record per harness (JSON in
-- ~/.local/state/omniwm/agents/usage/) and publish a compact summary
-- as the `agents_state` shell var; this widget is a passive display
-- over it. Any harness key in the state renders — no widget change
-- needed to add one. No data / stale data (>60s) renders dim and the
-- popout offers to start the tracker.
-- State: v1|ts=<epoch>|skills=<n>|name=<tui>,<installed>,<daemon>,<tokToday>,<promptsToday>,<limitPct>|...

local look = require("../lib/look")

local ORDER = { opencode = 1, claude = 2, codex = 3, grok = 4, agy = 5,
    cursor = 6, gemini = 7, qwen = 8, copilot = 9, vibe = 10, pi = 11, aider = 12,
    freepi = 13, omp = 14, sakana = 15, freebuff = 16 }
local LABELS = { opencode = "OpenCode", claude = "Claude", codex = "Codex",
    grok = "Grok", agy = "Antigravity", cursor = "Cursor", gemini = "Gemini",
    qwen = "Qwen Code", copilot = "Copilot", vibe = "Mistral Vibe",
    pi = "Pi", aider = "Aider", freepi = "Freepi", omp = "OMP",
    sakana = "Sakana AI", freebuff = "Freebuff" }
local STALE_AFTER = 60

local function parse(ctx)
    local raw = (ctx.data.vars or {}).agents_state
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local m = { ts = nil, skills = 0, rows = {}, running = 0, daemons = 0,
        tokens = 0, prompts = 0 }
    for field in string.gmatch(raw, "[^|]+") do
        local key, value = string.match(field, "^([^=]+)=(.*)$")
        if key == "ts" then
            m.ts = tonumber(value)
        elseif key == "skills" then
            m.skills = tonumber(value) or 0
        elseif key and key ~= "v1" then
            local nums = {}
            for n in string.gmatch(value, "-?%d+") do
                nums[#nums + 1] = tonumber(n)
            end
            if #nums >= 3 then
                -- Per-harness settings toggle (trackOpencode, ...);
                -- unknown harnesses have no setting and always show.
                local settings = ctx.data.settings or {}
                local trackKey = "track" .. key:sub(1, 1):upper() .. key:sub(2)
                if settings[trackKey] ~= false then
                    local r = { tui = nums[1], installed = nums[2] == 1,
                        daemon = nums[3], tokens = nums[4] or 0,
                        prompts = nums[5] or 0, limitPct = nums[6] or -1 }
                    m.rows[key] = r
                    m.running = m.running + r.tui
                    m.daemons = m.daemons + r.daemon
                    m.tokens = m.tokens + r.tokens
                    m.prompts = m.prompts + r.prompts
                end
            end
        end
    end
    m.order = {}
    for name in pairs(m.rows) do
        m.order[#m.order + 1] = name
    end
    table.sort(m.order, function(a, b)
        local oa, ob = ORDER[a] or 100, ORDER[b] or 100
        if oa ~= ob then
            return oa < ob
        end
        return a < b
    end)
    local now = ctx.data.seconds or os.time()
    m.stale = m.ts == nil or (now - m.ts) > STALE_AFTER
    return m
end

local function showIdle(ctx)
    return (ctx.data.settings or {}).showIdle ~= false
end

-- Keep the widget on the bar while any harness has a live usage bar, even
-- when no agent TUI is running, so the popout's meters stay reachable.
local function anyLimitBar(ctx, m)
    if not m or m.stale or (ctx.data.settings or {}).showLimitBars == false then
        return false
    end
    for _, name in ipairs(m.order) do
        if m.rows[name].limitPct >= 0 then
            return true
        end
    end
    return false
end

local function compact(n)
    if n >= 1000000 then
        return (string.format("%.1f", n / 1000000):gsub("%.0$", "")) .. "M"
    end
    if n >= 1000 then
        return (string.format("%.1f", n / 1000):gsub("%.0$", "")) .. "k"
    end
    return tostring(n)
end

local function label(name)
    return LABELS[name] or (name:sub(1, 1):upper() .. name:sub(2))
end

local function summary(m)
    local parts = {}
    for _, name in ipairs(m.order) do
        local r = m.rows[name]
        if r.tui > 0 then
            parts[#parts + 1] = label(name) .. " x" .. r.tui
        end
    end
    local head = if #parts == 0 then "Agents: none running"
        else "Agents: " .. table.concat(parts, ", ")
    if m.tokens > 0 then
        head = head .. " · " .. compact(m.tokens) .. " tok today"
    end
    return head
end

function render(ctx)
    -- Master settings toggle (`active`, not the reserved `enabled`):
    -- off collapses to zero width; re-enable from OmniWM settings.
    if (ctx.data.settings or {}).active == false then
        return ui.box{ w = 0, h = 0 }
    end
    local m = parse(ctx)
    local scale = look.scale(ctx)
    local vertical = ctx.data.bar.style.vertical
    local running = m and not m.stale and m.running or 0
    if running == 0 and not showIdle(ctx) and not anyLimitBar(ctx, m) then
        return ui.box{ w = 0, h = 0 }
    end
    local help = if m == nil then "Agents — tracker not running"
        elseif m.stale then "Agents — tracker data stale"
        else summary(m) .. " · " .. m.skills .. " skills in ~/.agents"
    -- Flame logo in the bar, in the default widget colour.
    local glyph = look.barGlyph(ctx, { name = "flame.fill", size = 14 * scale })
    if vertical then
        return look.bar(ctx, { onClick = ui.popout, help = help, gap = 1,
            glyph,
            if running > 0 then look.text{ text = tostring(running), size = 10 * scale,
                weight = "medium" } else nil })
    end
    -- Count only while running; idle keeps just the flask, no reserved
    -- slot — a start/stop resize is preferable to a permanent blank.
    if running > 0 then
        -- Fixed-width count slot so start/stop never resizes the bar.
        local slot = ui.stack{ key = "count", w = 12 * scale, align = "leading",
            look.text{ text = tostring(running), size = 13 * scale,
                weight = "medium" } }
        return look.bar(ctx, { onClick = ui.popout, help = help, gap = 1 * scale,
            glyph, slot })
    end
    return look.bar(ctx, { onClick = ui.popout, help = help, gap = 1 * scale,
        glyph })
end

-- Subscription usage meter (track + filled portion), following the
-- weather lib's track/fill pattern. Colour escalates near the cap.
local function limitBar(pct)
    local track = 160
    local filled = track * math.clamp(pct, 0, 100) / 100
    local color = if pct >= 90 then "#e5534b" elseif pct >= 75 then "#d29922" else "accent"
    return ui.row{ gap = 6,
        look.text{ text = "🔥", size = 12 },
        ui.stack{ w = track, h = 5, radius = 2, fill = "foreground/0.12",
            ui.box{ align = "leading", dx = 0, w = filled, h = 5, radius = 2, fill = color } },
        look.text{ text = pct .. "%", size = 11, color = "secondaryForeground" } }
end

local function harnessRow(ctx, m, name)
    local r = m.rows[name]
    -- Idle harnesses still get a row (name + dim dot, no status
    -- text); only never-installed, unused ones are hidden.
    if not r then
        return nil
    end
    local showLimitBars = (ctx.data.settings or {}).showLimitBars ~= false
    local hasUsage = r.tokens > 0 or r.prompts > 0 or showLimitBars and r.limitPct >= 0
    if not r.installed and r.tui == 0 and r.daemon == 0 and not hasUsage then
        return nil
    end
    local status, color = nil, "secondaryForeground"
    if r.tui > 0 then
        status = r.tui .. " running" .. if r.daemon > 0 then " +daemon" else ""
        color = "accent"
    end
    -- Daemon-only is NOT shown as running: no status text, dim dot
    -- (usage/limit bar below still renders when present).
    local usageParts = {}
    if r.tokens > 0 then
        usageParts[#usageParts + 1] = compact(r.tokens) .. " tok today"
    end
    if r.prompts > 0 then
        usageParts[#usageParts + 1] = r.prompts .. " prompts"
    end
    -- limitPct renders as the meter below, not as text here.
    -- Two-line row (name / status [/ usage]): a one-line status
    -- overflows the 320px panel next to the name.
    local textMax = look.width - 72
    local item = { w = look.width - 24, gap = 2, key = "row-" .. name,
        ui.row{ w = look.width - 24, gap = 8,
            ui.stack{ w = 8, h = 8, radius = 4,
                fill = if r.tui > 0 then "accent" else "foreground/0.25" },
            ui.column{ gap = 1, center = false, grow = 1,
                look.text{ text = label(name), size = 13, maxWidth = textMax },
                if status then look.text{ text = status, size = 12, color = color,
                    maxWidth = textMax } else nil,
                if #usageParts > 0 then look.text{ text = table.concat(usageParts, " · "),
                    size = 12, color = "secondaryForeground", maxWidth = textMax } else nil } } }
    if showLimitBars and r.limitPct >= 0 then
        item[#item + 1] = ui.row{ w = look.width - 24, gap = 8,
            ui.box{ w = 8, h = 1 }, limitBar(r.limitPct) }
    end
    return ui.column(item)
end

local function heroLine(m)
    -- Kept short enough for the 320px panel; daemon/skills detail
    -- lives in the rows below.
    local parts = {}
    if m.running > 0 then
        parts[#parts + 1] = m.running .. " running"
    end
    if m.tokens > 0 then
        parts[#parts + 1] = compact(m.tokens) .. " tok today"
    end
    if m.prompts > 0 then
        parts[#parts + 1] = m.prompts .. " prompts"
    end
    if #parts == 0 then
        return "No agents running"
    end
    return table.concat(parts, " · ")
end

function popout(ctx)
    local m = parse(ctx)
    local width = look.width
    local rows = { w = width, gap = 10, center = false,
        look.heading("Agents") }
    if not m then
        rows[#rows + 1] = look.group{ w = width,
            look.text{ text = "Tracker not running — no harness data. "
                .. "Start it to track ~/.agents harnesses.",
                size = 12, color = "secondaryForeground" } }
        rows[#rows + 1] = ui.stack{ w = width - 24, padY = 8, radius = look.radius(8),
            fill = "foreground/0.08", hover = "foreground/0.12", align = "center",
            onClick = function()
                omniwm.run("nohup python3 $HOME/.config/omniwm/shell/widgets/agents/poll.py --loop >/dev/null 2>&1 &")
            end,
            look.text{ text = "Start tracker", size = 13, weight = "medium" } }
        return look.panel(ctx, { w = width + 28, ui.column(rows) })
    end
    local group = { w = width }
    group[#group + 1] = ui.row{ w = width - 24, gap = 8,
        look.glyph{ name = "flame.fill", w = 16, h = 16, color = "secondaryForeground" },
        look.text{ text = heroLine(m), size = 13, weight = "medium", grow = 1,
            maxWidth = look.width - 64 } }
    for _, name in ipairs(m.order) do
        local row = harnessRow(ctx, m, name)
        if row then
            group[#group + 1] = row
        end
    end
    rows[#rows + 1] = look.group(group)
    if m.stale then
        rows[#rows + 1] = look.group{ w = width,
            look.text{ text = "Data stale — poll.py may not be running "
                .. "(shell/widgets/agents/poll.py --loop).",
                size = 12, color = "secondaryForeground" } }
    end
    return look.panel(ctx, { w = width + 28, ui.column(rows) })
end
