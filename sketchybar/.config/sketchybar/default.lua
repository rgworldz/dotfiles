local sbar = require("sketchybar")
local colors = require("colors")

sbar.default({
  padding_left = 6,
  padding_right = 6,
  icon = {
    font = {
      family = "Maple Mono NF",
      style = "Bold",
      size = 14.0,
    },
    color = colors.white,
  },
  label = {
    font = {
      family = "Maple Mono NF",
      style = "Bold",
      size = 14.0,
    },
    color = colors.white,
  },
  background = {
    corner_radius = 8,
    height = 26,
    color = colors.item_bg,
  },
})
