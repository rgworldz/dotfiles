-- Disabled: keep this module inert even if another config still requires it.
-- A bare `return` here is a syntax error (return must end a block); `do return
-- end` is valid Lua and still stops the file before any of the code below.
do return end

local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")

-- How long without input counts as a break, and when to nag.
local away_seconds = 5 * 60
local remind_seconds = 50 * 60
-- One idle check per tick: a 30s cadence keeps wakeups negligible while the
-- 5-minute reset and the 50-minute reminder stay within half a minute.
local tick_seconds = 30
-- If the gap between two ticks is this big, several ticks were skipped and the
-- Mac slept (lid closed, display off, system asleep). No timer runs in sleep.
local max_gap_seconds = tick_seconds * 4

local idle_bin = "/tmp/sketchybar-hid-idle"
local alert_color = 0xffff5f5f
local coffee_icon = utf8.char(0xf0176) -- md-coffee (away)
local laptop_icon = utf8.char(0xf0322) -- md-laptop (active)

local reminder = sbar.add("item", "reminder", {
	position = "right",
	padding_left = layout.right_spacing,
	padding_right = layout.right_spacing,
	icon = {
		string = laptop_icon,
		color = colors.white,
		padding_right = 6, -- inner gap between icon and label
	},
	background = { drawing = false },
	label = {
		string = "0m",
		color = colors.white,
	},
})

local session_start = os.time()
local last_sample = os.time()
local away = false
local reminded = false

local function shell_quote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function ensure_idle_bin()
	local source = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
		.. "/helpers/hid_idle.c"
	os.execute(
		"test "
			.. shell_quote(idle_bin)
			.. " -nt "
			.. shell_quote(source)
			.. " || clang -O2 -framework ApplicationServices -o "
			.. shell_quote(idle_bin)
			.. " "
			.. shell_quote(source)
	)
end

local function read_idle(callback)
	sbar.exec(shell_quote(idle_bin), function(output, code)
		local idle = tonumber(output)
		if code == 0 and idle then
			callback(idle)
			return
		end
		-- Fallback for machines without clang, ~15ms instead of ~2ms.
		sbar.exec(
			[[ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000000); exit}']],
			function(result)
				callback(tonumber(result) or 0)
			end
		)
	end)
end

local function format_elapsed(seconds)
	local minutes = math.floor(seconds / 60)
	if minutes < 60 then
		return string.format("%dm", minutes)
	end
	return string.format("%dh%02dm", math.floor(minutes / 60), minutes % 60)
end

-- The tick runs every 30s but the label only changes once a minute, so skip the
-- item update when nothing visible changed. Avoids a redraw twice per minute.
local shown = { icon = nil, color = nil, label = nil }

local function render(elapsed, away)
	local overdue = elapsed >= remind_seconds
	local color = overdue and alert_color or colors.white
	local icon = away and coffee_icon or laptop_icon
	local label = format_elapsed(elapsed)

	if icon == shown.icon and color == shown.color and label == shown.label then
		return
	end
	shown.icon, shown.color, shown.label = icon, color, label

	reminder:set({
		icon = {
			string = icon,
			color = color,
		},
		label = {
			string = label,
			color = color,
		},
	})
end

-- Notification Center always shows the sending app's icon (Script Editor), so the
-- coffee lives in the title as an emoji instead. No extra dependency needed.
local function notify_hydration()
	sbar.exec(
		[[osascript -e 'display notification "50 minutes at the keyboard — time to drink some water." with title "☕ Hydration reminder"']]
	)
end

-- A break starts the counter over: either still away (idle), or back at the
-- keyboard (idle small, session starts at that first input).
local woke_at = nil

-- Timestamp of a manual click reset; lets a pending sample() callback that was
-- already in flight (idle read before the click) skip clobbering it.
local click_reset_at = 0

local function begin_away()
	away = true
	reminded = false
	render(0, true)
end

local function begin_session(now, idle)
	away = false
	woke_at = nil
	reminded = false
	session_start = now - idle
	render(math.max(0, now - session_start), false)
end

local function sample()
	read_idle(function(idle)
		local now = os.time()
		local gap = now - last_sample
		last_sample = now

		-- A click reset just landed; don't let a stale in-flight read undo it.
		if now - click_reset_at < 1 then
			return
		end

		if gap > max_gap_seconds then
			-- The Mac slept (no ticks ran while the lid was closed). The CG idle
			-- clock pauses during sleep, so after wake it still looks "active".
			-- Show coffee until an event lands *after* the wake instead.
			begin_away()
			woke_at = now
			sbar.delay(3, sample)
			return
		end

		if away then
			if woke_at then
				-- Came back only if idle restarted after the wake; with no
				-- input, idle is at least the time spent awake.
				if idle <= now - woke_at - 2 then
					begin_session(now, idle)
				end
				return
			end
			if idle < away_seconds then
				begin_session(now, idle)
			end
			return
		end

		if idle >= away_seconds then
			begin_away()
			return
		end

		local elapsed = now - session_start
		if elapsed >= remind_seconds and not reminded then
			reminded = true
			notify_hydration()
		end
		render(elapsed, false)
	end)
end

local function schedule()
	sample()
	sbar.delay(tick_seconds, schedule)
end

reminder:subscribe("system_woke", sample)

-- Clicking the widget resets the active-session counter (and any overdue nag).
reminder:subscribe("mouse.clicked", function(env)
	local now = os.time()
	local f = io.open("/tmp/reminder_click.log", "a")
	if f then
		f:write(string.format("click button=%s sender=%s name=%s now=%s\n", tostring(env and env.BUTTON), tostring(env and env.SENDER), tostring(env and env.NAME), tostring(now)))
		f:close()
	end
	click_reset_at = now
	begin_session(now, 0)
	local g = io.open("/tmp/reminder_click.log", "a")
	if g then
		g:write(string.format("after-reset label=%s\n", tostring(now - session_start)))
		g:close()
	end
end)

ensure_idle_bin()
schedule()
