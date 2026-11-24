local sbar = require("sketchybar")
local colors = require("colors")

sbar.bar({
  position = "top",
  height = 28,
  blur_radius = 40,
  color = colors.bar_bg,
  corner_radius = 14,
  margin = 10,
  y_offset = 6,
  padding_left = 10,
  padding_right = 10,
})
