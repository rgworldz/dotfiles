local sbar = require("sketchybar")

local clock = sbar.add("item", "clock", {
  position = "right",
  update_freq = 10,
  background = { drawing = false },
  padding_left = 8,
  padding_right = 4,
})

local function update()
  clock:set({ label = os.date("%a %d %b %I:%M") })
end

clock:subscribe({ "routine", "system_woke" }, update)
update()
