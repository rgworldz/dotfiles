local sbar = require("sketchybar")
local colors = require("colors")

sbar.bar({
	position = "top",
	height = 28,
	-- Frosted dark glass: a moderate blur keeps the glass look without paying
	-- for a large radius on every composited frame.
	blur_radius = 40,
	-- ...with a subtle edge + shadow for definition.
	color = colors.bar_bg,
	corner_radius = 14,
	margin = 10,
	y_offset = 6,
	padding_left = 10,
	padding_right = 10,
	-- Subtle edge for definition; the shadow pass is skipped to save
	-- compositor work on battery.
	border_width = 1,
	border_color = colors.bar_border,
	shadow = false,
})
