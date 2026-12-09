local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")

local clock = sbar.add("item", "clock", {
  position = "right",
  padding_left = layout.right_spacing,
  padding_right = layout.right_spacing,
  update_freq = 60,
  background = { drawing = false },
  popup = {
    align = "right",
    background = {
      color = 0xee181825,
      border_color = 0x30ffffff,
      border_width = 1,
      corner_radius = 8,
    },
  },
})

local clock_date = sbar.add("item", "clock.date", {
  position = "popup." .. clock.name,
  icon = { drawing = false },
  label = {
    font = {
      family = "FantasqueSansM Nerd Font",
      style = "Bold",
      size = 13.0,
    },
    color = colors.white,
    padding_left = 8,
    padding_right = 8,
  },
  background = { drawing = false },
})

local last_label

local function update()
  local label = os.date("%I:%M")
  -- routine and system_woke can land in the same minute; skip the redraw when
  -- the rendered text is unchanged.
  if label == last_label then
    return
  end
  last_label = label
  clock:set({ label = label })
end

local hide_generation = 0

local function show_date()
  hide_generation = hide_generation + 1
  clock_date:set({ label = { string = os.date("%A, %d %B %Y") } })
  clock:set({ popup = { drawing = true } })
end

local function schedule_hide()
  hide_generation = hide_generation + 1
  local generation = hide_generation
  sbar.delay(0.5, function()
    if generation == hide_generation then
      clock:set({ popup = { drawing = false } })
    end
  end)
end

clock:subscribe({ "routine", "system_woke" }, update)
clock:subscribe("mouse.entered", show_date)
clock:subscribe("mouse.exited", schedule_hide)
clock:subscribe("mouse.exited.global", schedule_hide)
clock:subscribe("mouse.clicked", function()
  clock:set({ popup = { drawing = "toggle" } })
end)
clock_date:subscribe("mouse.entered", function()
  hide_generation = hide_generation + 1
end)
clock_date:subscribe({ "mouse.exited", "mouse.exited.global" }, schedule_hide)
update()
