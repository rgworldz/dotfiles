local sbar = require("sketchybar")
local layout = require("default")
local util = require("util")

-- Now-playing readout. Pure Lua: a 2s routine poll asks media-control for
-- the current track (jq picks the three fields the item needs) and redraws
-- only when something actually changed. No watcher process, no state file,
-- no custom events. Loaded after volume so it sits immediately left of it
-- (right items stack in reverse creation order).
local media = sbar.add("item", "media", {
	position = "right",
	drawing = false,
	update_freq = 2,
	padding_left = layout.right_spacing,
	padding_right = layout.right_spacing,
	icon = {
		font = util.font(15.0),
		padding_left = 10,
		padding_right = 2,
	},
	label = {
		font = util.font(13.0),
		padding_left = 2,
		padding_right = 10,
		max_chars = 24,
	},
	background = { drawing = false },
})

local icon_play = utf8.char(0xf04b)
local icon_pause = utf8.char(0xf04c)

-- One exec per refresh, ~40ms. Guarded so a slow answer can't stack calls.
local in_flight = false
local cur_icon -- nil = unknown yet / hidden, else the glyph on screen
local cur_text = ""

local function show(icon, text)
	if icon == cur_icon and text == cur_text then
		return
	end
	cur_icon, cur_text = icon, text
	media:set({ drawing = true, icon = { string = icon }, label = { string = text } })
end

local function hide()
	if cur_icon == nil then
		return
	end
	cur_icon, cur_text = nil, ""
	media:set({ drawing = false })
end

local function refresh()
	if in_flight then
		return
	end
	in_flight = true
	local cmd = "/opt/homebrew/bin/media-control get 2>/dev/null | "
		.. "/opt/homebrew/bin/jq -r '\"\\(.title // \"\")\\t\\(.artist // \"\")\\t\\(.playing // false)\"'"
	sbar.exec(cmd, function(out)
		in_flight = false
		out = tostring(out or "")
		local tab1 = out:find("\t", 1, true)
		if not tab1 or tab1 == 1 then
			hide()
			return
		end
		local title = out:sub(1, tab1 - 1)
		local rest = out:sub(tab1 + 1)
		local tab2 = rest:find("\t", 1, true)
		local artist = tab2 and rest:sub(1, tab2 - 1) or rest:match("^([^\n]*)") or ""
		local playing = tab2 and rest:sub(tab2 + 1):find("true", 1, true) ~= nil
		local text = artist ~= "" and (title .. " — " .. artist) or title
		show(playing and icon_pause or icon_play, text)
	end)
end

media:subscribe({ "routine", "system_woke", "front_app_switched" }, refresh)

media:subscribe("mouse.clicked", function(env)
	-- Optimistic flip from what is on screen; the refresh below reconciles
	-- if the command did not take.
	if cur_icon then
		cur_icon = cur_icon == icon_pause and icon_play or icon_pause
		media:set({ icon = { string = cur_icon } })
	end
	local cmd = env.BUTTON == "right" and "next-track" or "toggle-play-pause"
	sbar.exec("/opt/homebrew/bin/media-control " .. cmd, function()
		sbar.delay(0.3, refresh)
	end)
end)

refresh()
