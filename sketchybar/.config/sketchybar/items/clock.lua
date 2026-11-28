local sbar = require("sketchybar")
local layout = require("default")

local clock = sbar.add("item", "clock", {
  position = "right",
  padding_left = layout.right_spacing,
  padding_right = layout.right_spacing,
  update_freq = 60,
  background = { drawing = false },
})

local last_label

local function update()
  local label = os.date("%a %d %b %I:%M")
  -- routine and system_woke can land in the same minute; skip the redraw when
  -- the rendered text is unchanged.
  if label == last_label then
    return
  end
  last_label = label
  clock:set({ label = label })
end

clock:subscribe({ "routine", "system_woke" }, update)
update()
