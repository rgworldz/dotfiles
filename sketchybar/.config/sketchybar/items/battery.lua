local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")

local discharge_icons = {
	[0] = utf8.char(0xf008e),
	[10] = utf8.char(0xf007a),
	[20] = utf8.char(0xf007b),
	[30] = utf8.char(0xf007c),
	[40] = utf8.char(0xf007d),
	[50] = utf8.char(0xf007e),
	[60] = utf8.char(0xf007f),
	[70] = utf8.char(0xf0080),
	[80] = utf8.char(0xf0081),
	[90] = utf8.char(0xf0082),
	[100] = utf8.char(0xf0079),
}

local charge_icons = {
	[0] = utf8.char(0xf089f),
	[10] = utf8.char(0xf089c),
	[20] = utf8.char(0xf0086),
	[30] = utf8.char(0xf0087),
	[40] = utf8.char(0xf0088),
	[50] = utf8.char(0xf089d),
	[60] = utf8.char(0xf0089),
	[70] = utf8.char(0xf089e),
	[80] = utf8.char(0xf008a),
	[90] = utf8.char(0xf008b),
	[100] = utf8.char(0xf0085),
}

local battery = sbar.add("item", "battery", {
	position = "right",
	padding_left = layout.right_spacing,
	padding_right = layout.right_spacing,
	-- Battery percent moves slowly and power_source_change covers plug/unplug,
	-- so this is only a safety net for the 10% icon buckets. A bucket needs
	-- ~50 minutes to change, so a 30-minute tick loses nothing and is 3x fewer
	-- pmset spawns than the old 10-minute tick.
	update_freq = 1800,
	background = { drawing = false },
	icon = {
		font = {
			family = "JetBrainsMono Nerd Font",
			style = "Regular",
			size = 16.0,
		},
	},
	label = {
		drawing = false,
		font = {
			family = "JetBrainsMono Nerd Font",
			style = "Regular",
			size = 14.0,
		},
	},
	popup = {
		align = "center",
		background = {
			color = 0xee181825,
			border_color = 0x30ffffff,
			border_width = 1,
			corner_radius = 8,
		},
	},
})

local battery_popup = sbar.add("item", "battery.popup", {
	position = "popup." .. battery.name,
	icon = { drawing = false },
	label = {
		font = {
			family = "JetBrainsMono Nerd Font",
			style = "Regular",
			size = 14.0,
		},
		color = colors.white,
		padding_left = 8,
		padding_right = 8,
	},
	background = { drawing = false },
})

local function level(percent)
	if percent >= 100 then
		return 100
	end
	if percent < 10 then
		return 0
	end
	return math.floor(percent / 10) * 10
end

local function icon_for(percent, charging)
	local icons = charging and charge_icons or discharge_icons
	return icons[level(percent)]
end

local last_icon
local last_text

local function refresh()
	sbar.exec("pmset -g batt", function(output, code)
		if code ~= 0 or type(output) ~= "string" then
			return
		end

		local percent = tonumber(output:match("(%d+)%%"))
		if not percent then
			return
		end

		local charging = output:find("AC Power", 1, true) ~= nil
		local status = output:match("%%;%s*([^;]+)") or ""
		local remaining = output:match("(%d+:%d+)%s+remaining")

		local text = string.format("%d%%", percent)
		if status:find("charging") and remaining then
			text = string.format("%d%% • Charging (%s)", percent, remaining)
		elseif status:find("charging") then
			text = string.format("%d%% • Charging", percent)
		elseif status:find("charged") then
			text = string.format("%d%% • Fully Charged", percent)
		elseif remaining then
			text = string.format("%d%% • %s left", percent, remaining)
		end

		-- pmset runs every few minutes but the values rarely move. Setting an
		-- identical string still triggers a redraw, so compare first.
		local icon = icon_for(percent, charging)
		if icon ~= last_icon then
			last_icon = icon
			battery:set({ icon = { string = icon } })
		end
		if text ~= last_text then
			last_text = text
			battery_popup:set({ label = { string = text } })
		end
	end)
end

local hide_generation = 0

local function show_tooltip()
	hide_generation = hide_generation + 1
	refresh()
	battery:set({ popup = { drawing = true } })
end

local function schedule_hide()
	hide_generation = hide_generation + 1
	local generation = hide_generation
	-- 0.5s debounce gives smooth transition between icon and popup,
	-- and dismisses cleanly after cursor moves away.
	sbar.delay(0.5, function()
		if generation == hide_generation then
			battery:set({ popup = { drawing = false } })
		end
	end)
end

battery:subscribe({ "routine", "system_woke", "power_source_change" }, refresh)

battery:subscribe("mouse.entered", show_tooltip)
battery:subscribe("mouse.exited", schedule_hide)
battery:subscribe("mouse.exited.global", schedule_hide)
battery:subscribe("mouse.clicked", function()
	battery:set({ popup = { drawing = "toggle" } })
end)

battery_popup:subscribe("mouse.entered", show_tooltip)
battery_popup:subscribe("mouse.exited", schedule_hide)
battery_popup:subscribe("mouse.exited.global", schedule_hide)

refresh()
