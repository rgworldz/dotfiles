local sbar = require("sketchybar")
local layout = require("default")

local headphone_muted = utf8.char(0xf1850)
local headphone_on = utf8.char(0xf184f)
local speaker_muted = utf8.char(0xeee8)
local speaker_low = utf8.char(0xf027)
local speaker_mid = utf8.char(0xefcf)
local speaker_high = utf8.char(0xf028)

local volume = sbar.add("item", "volume", {
	position = "right",
	padding_left = layout.right_spacing,
	padding_right = layout.right_spacing,
	icon = {
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 17.0,
		},
	},
	label = {
		drawing = false,
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 14.0,
		},
	},
	background = { drawing = false },
})

-- The helper posts this distributed notification whenever it rewrites the
-- state file, so the item reacts to changes instead of polling for them.
sbar.add("event", "volume_state", "com.rg8.sketchybar.volume")

local level = 0
local muted = false
local headphone = false
local last_state = ""
local last_icon = ""
local state_path = "/tmp/sketchybar-volume-state"
local helper_bin = "/tmp/sketchybar-volume-watch"

local function icon_for()
	if muted or level == 0 then
		return headphone and headphone_muted or speaker_muted
	end
	if headphone then
		return headphone_on
	end
	-- The medium glyph looks nearly identical to low at bar size, so only
	-- treat the lower half of the range as "quiet".
	if level <= 20 then
		return speaker_low
	end
	if level < 50 then
		return speaker_mid
	end
	return speaker_high
end

local function apply()
	local icon = icon_for()
	-- Skip :set() when the icon glyph has not changed; prevents a redraw on
	-- system_woke when the volume state file is unchanged.
	if icon == last_icon then
		return
	end
	last_icon = icon
	volume:set({ icon = { string = icon } })
end

local function uses_headphone(source, name)
	if source == "hdpn" then
		return true
	end
	local lower = (name or ""):lower()
	return lower:find("airpod", 1, true) ~= nil
		or lower:find("beats", 1, true) ~= nil
		or lower:find("headphone", 1, true) ~= nil
end

local function read_state()
	local file = io.open(state_path, "r")
	if not file then
		return
	end
	local line = file:read("*l")
	file:close()
	if not line then
		return
	end

	local mute_bit, value, source, name = line:match("^2%s+(%d+)%s+(%d+)%s+(%S+)%s*(.*)$")
	if not mute_bit then
		return
	end

	local signature = mute_bit .. ":" .. value .. ":" .. source .. ":" .. name
	if signature == last_state then
		return
	end
	last_state = signature
	muted = mute_bit == "1"
	level = tonumber(value) or 0
	headphone = uses_headphone(source, name)
	apply()
end

local function shell_quote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function read_pid()
	local pid_file = io.open(state_path .. ".pid", "r")
	if not pid_file then
		return nil
	end
	local pid = pid_file:read("*n")
	pid_file:close()
	return pid
end

local function ensure_watcher()
	local source = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
		.. "/helpers/volume_watch.c"
	os.execute(
		"test "
			.. shell_quote(helper_bin)
			.. " -nt "
			.. shell_quote(source)
			.. " || clang -O2 -framework CoreAudio -framework CoreFoundation -o "
			.. shell_quote(helper_bin)
			.. " "
			.. shell_quote(source)
	)

	-- Kill any stray helper from a previous config load. A pid-file check alone
	-- can miss one that was spawned but has not written its pid yet.
	os.execute("pkill -f " .. shell_quote(helper_bin) .. " 2>/dev/null")
	sbar.exec("exec " .. shell_quote(helper_bin) .. " " .. shell_quote(state_path))
end

-- Safety net: notifications cover every normal change. This also restarts a
-- helper that died, so a crash cannot freeze the icon. A ten-minute check is
-- cheap and still recovers a dead helper quickly. The liveness probe uses
-- sbar.exec instead of os.execute: a blocking shell spawn every poll stalls the
-- Lua event loop, and the helper is event-driven anyway.
local function poll()
	local pid = read_pid()
	if not pid then
		ensure_watcher()
		read_state()
	else
		sbar.exec("kill -0 " .. string.format("%d", pid) .. " 2>/dev/null", function(_, code)
			if code ~= 0 then
				ensure_watcher()
			end
			-- read_state applies on change; an unconditional apply here would repaint
			-- the item every poll for no reason.
			read_state()
		end)
	end
	sbar.delay(600, poll)
end

volume:subscribe({ "volume_state", "volume_change" }, read_state)
volume:subscribe("system_woke", function()
	last_state = ""
	read_state()
end)
volume:subscribe("mouse.clicked", function(env)
	if env.BUTTON ~= "left" then
		return
	end
	sbar.exec("osascript -e 'set volume output muted not (output muted of (get volume settings))'")
end)

-- Scroll on the icon changes volume; SCROLL_DELTA sign follows wheel dir.
volume:subscribe("mouse.scrolled", function(env)
	local delta = tonumber(env.SCROLL_DELTA) or 0
	if delta == 0 then
		return
	end
	local target = math.max(0, math.min(100, level + (delta > 0 and 5 or -5)))
	sbar.exec(string.format("osascript -e 'set volume output volume %d'", target))
end)

ensure_watcher()
read_state()
-- First poll is delayed: sbar.exec is async, so an immediate poll would see a
-- stale pid file and start a second helper.
sbar.delay(60, poll)
