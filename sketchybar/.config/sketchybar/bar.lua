local sbar = require("sketchybar")
local colors = require("colors")

sbar.bar({
	position = "top",
	height = 28,
	-- Pure glass: no tint, just a strong blur...
	blur_radius = 80,
	-- ...with a subtle edge + shadow for definition.
	color = colors.bar_bg,
	corner_radius = 14,
	margin = 10,
	y_offset = 6,
	padding_left = 10,
	padding_right = 10,
	-- Subtle edge + drop shadow lift the bar off the desktop.
	border_width = 1,
	border_color = colors.bar_border,
	shadow = true,
})
