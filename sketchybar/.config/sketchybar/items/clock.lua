local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")
local util = require("util")

local clock = sbar.add("item", "clock", {
  position = "right",
  padding_left = layout.right_spacing,
  padding_right = layout.right_spacing,
  update_freq = 60,
  background = { drawing = false },
  popup = { align = "right", background = util.popup_bg() },
})

local clock_date = sbar.add("item", "clock.date", {
  position = "popup." .. clock.name,
  icon = { drawing = false },
  label = {
    font = util.font(13.0),
    color = colors.white,
    padding_left = 8,
    padding_right = 8,
  },
  background = { drawing = false },
})

local cancel_hide, schedule_hide = util.hide_debounce(clock, 0.5)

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

local function show_date()
  cancel_hide()
  clock_date:set({ label = { string = os.date("%A, %d %B %Y") } })
  clock:set({ popup = { drawing = true } })
end

clock:subscribe({ "routine", "system_woke" }, update)
clock:subscribe("mouse.entered", show_date)
clock:subscribe("mouse.exited", schedule_hide)
clock:subscribe("mouse.exited.global", schedule_hide)
clock:subscribe("mouse.clicked", function()
  clock:set({ popup = { drawing = "toggle" } })
end)
clock_date:subscribe("mouse.entered", cancel_hide)
clock_date:subscribe({ "mouse.exited", "mouse.exited.global" }, schedule_hide)
update()
