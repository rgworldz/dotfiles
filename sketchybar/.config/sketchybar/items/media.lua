local sbar = require("sketchybar")
local layout = require("default")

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
		font = { family = "FantasqueSansM Nerd Font", style = "Bold", size = 15.0 },
		padding_left = 10,
		padding_right = 2,
	},
	label = {
		font = { family = "FantasqueSansM Nerd Font", style = "Bold", size = 13.0 },
		padding_left = 2,
		padding_right = 10,
		max_chars = 24,
	},
	background = { drawing = false },
})

local icons = {
	play = utf8.char(0xf04b),
	pause = utf8.char(0xf04c),
}

-- One exec per refresh, ~40ms. Guarded so a slow answer can't stack calls.
local in_flight = false
local last_shown = false -- false = unknown yet, "" = hidden, else icon..text

local function show(icon, text)
	local key = icon .. "\0" .. text
	if key == last_shown then
		return
	end
	last_shown = key
	media:set({ drawing = true, icon = { string = icon }, label = { string = text } })
end

local function hide()
	if last_shown == "" then
		return
	end
	last_shown = ""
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
		local fields = {}
		for field in tostring(out or ""):gmatch("([^\t]*)\t?") do
			fields[#fields + 1] = field
		end
		local title = fields[1] or ""
		if title == "" then
			hide()
			return
		end
		local artist = fields[2] or ""
		local text = artist ~= "" and (title .. " — " .. artist) or title
		show(fields[3] == "true" and icons.pause or icons.play, text)
	end)
end

media:subscribe({ "routine", "system_woke", "front_app_switched" }, refresh)

media:subscribe("mouse.clicked", function(env)
	-- Optimistic flip from what is on screen; the refresh below reconciles
	-- if the command did not take.
	if last_shown ~= "" and last_shown then
		local icon, text = last_shown:match("^([^\0]*)\0(.*)$")
		if icon and text then
			last_shown = (icon == icons.pause and icons.play or icons.pause) .. "\0" .. text
			media:set({ icon = { string = last_shown:match("^([^\0]*)") } })
		end
	end
	local cmd = env.BUTTON == "right" and "next-track" or "toggle-play-pause"
	sbar.exec("/opt/homebrew/bin/media-control " .. cmd, function()
		sbar.delay(0.3, refresh)
	end)
end)

refresh()
