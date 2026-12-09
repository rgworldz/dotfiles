local sbar = require("sketchybar")
local colors = require("colors")

sbar.bar({
	position = "top",
	-- Above the autohidden menu bar: without this, the revealed menu bar
	-- window covers the top ~38pt on the notch Air and steals every click
	-- (mouse.entered still fires, mouse.clicked never reaches items).
	topmost = true,
	height = 32,
	-- Frosted dark glass: a moderate blur keeps the glass look without paying
	-- for a large radius on every composited frame.
	blur_radius = 40,
	-- ...with a subtle edge + shadow for definition.
	color = colors.bar_bg,
	corner_radius = 16,
	margin = 10,
	-- Lowered from 6: at 6px the cursor overshoots into the top 2px edge
	-- zone on its way to a click, revealing the autohidden macOS menu bar
	-- behind the pill. At 8px clicks from below never touch that zone,
	-- without the pill crowding the window border below it (bar is 32px
	-- tall now, so the offset drops to keep the same bottom gap).
	y_offset = 8,
	padding_left = 10,
	padding_right = 10,
	-- Subtle edge for definition; the shadow pass is skipped to save
	-- compositor work on battery.
	border_width = 1,
	border_color = colors.bar_border,
	shadow = false,
})
