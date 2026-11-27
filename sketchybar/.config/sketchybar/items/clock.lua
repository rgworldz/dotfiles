local sbar = require("sketchybar")
local layout = require("default")

local clock = sbar.add("item", "clock", {
  position = "right",
  padding_left = layout.right_spacing,
  padding_right = layout.right_spacing,
  update_freq = 60,
  background = { drawing = false },
})

local function update()
  clock:set({ label = os.date("%a %d %b %I:%M") })
end

clock:subscribe({ "routine", "system_woke" }, update)
update()
