local sbar = require("sketchybar")

-- Maple Mono NF Bold at 14px advances 600/1000, so one cell is 8.4pt.
local CELL = 8.4

local discharge_icons = {
  [0] = utf8.char(0xf008e),
  [10] = utf8.char(0xf007a),
  [20] = utf8.char(0xf007b),
  [30] = utf8.char(0xf007c),
  [40] = utf8.char(0xf007d),
  [50] = utf8.char(0xf007e),
  [60] = utf8.char(0xf007f),
  [70] = utf8.char(0xf0080),
  [80] = utf8.char(0xf0081),
  [90] = utf8.char(0xf0082),
  [100] = utf8.char(0xf0079),
}

local charge_icons = {
  [0] = utf8.char(0xf089f),
  [10] = utf8.char(0xf089c),
  [20] = utf8.char(0xf0086),
  [30] = utf8.char(0xf0087),
  [40] = utf8.char(0xf0088),
  [50] = utf8.char(0xf089d),
  [60] = utf8.char(0xf0089),
  [70] = utf8.char(0xf089e),
  [80] = utf8.char(0xf008a),
  [90] = utf8.char(0xf008b),
  [100] = utf8.char(0xf0085),
}

local battery = sbar.add("item", "battery", {
  position = "right",
  update_freq = 60,
  background = { drawing = false },
  label = {
    string = "",
    width = 0,
    padding_left = 0,
    padding_right = 0,
  },
  icon = {
    font = {
      family = "Maple Mono NF",
      style = "Bold",
      size = 14.0,
    },
    padding_left = 6,
    padding_right = 6,
  },
  padding_left = 6,
  padding_right = 8,
})

local hovering = false
local hide_pending = false
local hide_generation = 0
local open_width = 0
local reading = {}
local bounds = {}
local bounds_at = 0

local function level(percent)
  if percent >= 100 then
    return 100
  end
  if percent < 10 then
    return 0
  end
  return math.floor(percent / 10) * 10
end

local function icon_for(percent, charging)
  local icons = charging and charge_icons or discharge_icons
  return icons[level(percent)]
end

local function label_for(percent)
  return string.format("%d%%", percent)
end

local function text_width(text)
  local chars = utf8.len(text) or #text
  return math.ceil(chars * CELL) + 4
end

local function sync_label(animated)
  local text = ""
  local width = 0
  if reading.percent and hovering then
    text = label_for(reading.percent)
    width = text_width(text)
  elseif reading.percent then
    text = label_for(reading.percent)
  end

  battery:set({ label = { string = text } })
  if width == open_width then
    return
  end

  open_width = width
  local padding = width > 0 and 4 or 0
  local function apply()
    battery:set({
      label = {
        width = width,
        padding_left = padding,
      },
    })
  end

  if animated then
    sbar.animate("tanh", 16, apply)
  else
    apply()
  end
end

local function refresh()
  sbar.exec("pmset -g batt", function(output, code)
    if code ~= 0 or type(output) ~= "string" then
      return
    end

    local percent = tonumber(output:match("(%d+)%%"))
    if not percent then
      return
    end

    reading.percent = percent
    reading.charging = output:find("AC Power", 1, true) ~= nil

    battery:set({ icon = { string = icon_for(percent, reading.charging) } })
    sync_label(hovering)
  end)
end

local point_path = "/tmp/sketchybar-mouse-point.xy"
local helper_bin = "/tmp/sketchybar-mouse-point"

local function show_info()
  hide_pending = false
  hide_generation = hide_generation + 1
  local was_hovering = hovering
  hovering = true
  sync_label(true)
  if not was_hovering then
    refresh()
  end
end

local function schedule_hide()
  if hide_pending or not hovering then
    return
  end
  hovering = false
  hide_pending = true
  hide_generation = hide_generation + 1
  local generation = hide_generation
  sbar.delay(0.35, function()
    hide_pending = false
    if generation ~= hide_generation or hovering then
      return
    end
    sync_label(true)
  end)
end

local function refresh_bounds()
  local info = battery:query()
  local next_bounds = {}
  if info and info.bounding_rects then
    for _, rect in pairs(info.bounding_rects) do
      if rect.origin and rect.size then
        next_bounds[#next_bounds + 1] = {
          x = rect.origin[1],
          y = rect.origin[2],
          w = rect.size[1],
          h = rect.size[2],
        }
      end
    end
  end
  if #next_bounds > 0 then
    bounds = next_bounds
    bounds_at = os.time()
  end
end

local function pointer_over_battery(x, y)
  for _, rect in ipairs(bounds) do
    -- The label grows to the left. Extra slop covers the bar edge below the icon,
    -- which is where a pointer enters when it comes up from the desktop.
    if x >= rect.x - 10 and x <= rect.x + rect.w + 10
        and y >= rect.y - 6 and y <= rect.y + rect.h + 16 then
      return true
    end
  end
  return false
end

local function read_cursor()
  local file = io.open(point_path, "r")
  if not file then
    return nil
  end
  local x, y = file:read("*n", "*n")
  file:close()
  if not x or not y then
    return nil
  end
  return x, y
end

local function ensure_pointer_watcher()
  local source = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
    .. "/helpers/mouse_point.c"

  local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
  end

  os.execute(
    "test "
      .. shell_quote(helper_bin)
      .. " -nt "
      .. shell_quote(source)
      .. " || clang -O2 -framework CoreGraphics -framework CoreFoundation -o "
      .. shell_quote(helper_bin)
      .. " "
      .. shell_quote(source)
  )

  local alive = false
  local pid_file = io.open(point_path .. ".pid", "r")
  if pid_file then
    local pid = pid_file:read("*n")
    pid_file:close()
    if pid and os.execute("kill -0 " .. pid .. " 2>/dev/null") == true then
      alive = true
    end
  end
  if not alive then
    sbar.exec("exec " .. shell_quote(helper_bin) .. " " .. shell_quote(point_path))
  end
end

local watch_tick = 0

local function watch_pointer()
  watch_tick = watch_tick + 1
  local x, y = read_cursor()
  if x then
    if os.time() - bounds_at >= 2 or (hovering and watch_tick % 3 == 0) then
      refresh_bounds()
    end
    if pointer_over_battery(x, y) then
      if not hovering then
        show_info()
      end
    elseif hovering then
      schedule_hide()
    end
  end
  sbar.delay(0.08, watch_pointer)
end

battery:subscribe({ "routine", "system_woke", "power_source_change" }, refresh)

battery:subscribe("mouse.entered", show_info)
battery:subscribe("mouse.clicked", show_info)
battery:subscribe("mouse.exited", schedule_hide)
battery:subscribe("mouse.exited.global", schedule_hide)

refresh()
refresh_bounds()
ensure_pointer_watcher()
watch_pointer()
