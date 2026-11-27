local sbar = require("sketchybar")
local colors = require("colors")

-- Single spacing unit: each item gets this much margin per side, so adjacent
-- widgets are always 2x apart. Icon/label padding is only for spacing inside a
-- widget (e.g. the reminder's icon and label). Tune here, not per item.
-- The workspace cluster uses this same value, but as icon padding only.
local spacing = 8

-- Icon-only widgets on the right look cramped at the base spacing, so they get
-- a wider margin per side. Adjacent right widgets end up 20px apart.
local right_spacing = 10

sbar.default({
  padding_left = spacing,
  padding_right = spacing,
  icon = {
    font = {
      family = "JetBrainsMono Nerd Font",
      style = "Regular",
      size = 13.0,
    },
    color = colors.white,
  },
  label = {
    font = {
      family = "JetBrainsMono Nerd Font",
      style = "Regular",
      size = 13.0,
    },
    color = colors.white,
  },
  background = {
    corner_radius = 8,
    height = 26,
    color = colors.item_bg,
  },
})

-- Shared layout values for items that need to opt out of the default spacing.
return {
  spacing = spacing,
  right_spacing = right_spacing,
}
