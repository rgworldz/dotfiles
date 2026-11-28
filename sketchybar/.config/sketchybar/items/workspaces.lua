local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")

-- One inset for the apple and every workspace. Item padding is 0 so the
-- default item margin is not added again, and focus changes do not resize
-- the row the way the old pill highlight did.
local pad = layout.spacing
local slot_pad = 6

-- Mono keeps each shape centered in a uniform box sized for the 13pt glyph
-- so gaps stay even across all workspaces.
local glyph_font = {
  family = "JetBrainsMono Nerd Font Mono",
  style = "Regular",
  size = 13.0,
}

local shapes = {
  [1] = { idle = "○", active = "●" },
  [2] = { idle = "○", active = "●" },
  [3] = { idle = "○", active = "●" },
  [4] = { idle = "○", active = "●" },
}

local workspace_count = #shapes
local slot_box = 9
local slot_widths = {}
local slot_x = {}
local total_width = 0
for sid = 1, workspace_count do
  local width = slot_box + slot_pad * 2
  slot_widths[sid] = width
  slot_x[sid] = total_width
  total_width = total_width + width
end

-- The mono apple is shrunk into one cell, so the logo uses the full nerd
-- glyph. 16pt keeps the logo clearly larger than the 13pt digits: ink is
-- 13.0px tall against 9.5 for a digit. 12 is the glyph box at 16pt, and the
-- slot is that box plus the same inset as the digits.
local apple_font = {
  family = "JetBrainsMono Nerd Font",
  style = "Regular",
  size = 18.0,
}
local apple_slot = 12 + pad * 2

-- Font Awesome apple.
local apple_icon = utf8.char(0xF179)

-- The mark and the jelly trail use the Scene accent, not a fixed white.
-- Scene rewrites scene-theme.conf; active_border_color is the same color it
-- puts on the window border. Digits stay white. Decay is 0.1s on a fast jump
-- and 0.4s on a slow one. The mark stretches, then the tail catches up.
-- Sketchybar counts animation time in 60Hz frames, not seconds.
local theme_file = os.getenv("HOME") .. "/.config/kitty/scene-theme.conf"
local dot_rgb = 0xffffff
local trail_rgb = 0xffffff
local theme_stamp = ""
local theme_generation = 0
local decay_fast = 0.1
local decay_slow = 0.4
local frame_rate = 60
local trail_alpha = 0xe0
-- Ink of the 13pt mark is 7.8px. 8 keeps the trail a pill of that ink,
-- not a bar behind the digits.
local body_height = 8

local function trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function with_alpha(alpha, rgb)
  return alpha * 16777216 + rgb
end

local function read_file(path)
  local file = io.open(path, "r")
  if not file then
    return ""
  end
  local text = file:read("*a") or ""
  file:close()
  return text
end

-- Scene's accent. Cursor in these themes is near the foreground, so the mark
-- would still look white if it followed that.
local function accent_from(text)
  local values = {}
  for line in text:gmatch("[^\n]+") do
    local key, hex = line:match("^%s*([%w_]+)%s+#(%x%x%x%x%x%x)%s*$")
    if key then
      values[key] = tonumber(hex, 16)
    end
  end
  return values.active_border_color or values.active_tab_background or values.cursor or 0xffffff
end

local function dot_color()
  return with_alpha(0xff, dot_rgb)
end

local function trail_color()
  return with_alpha(trail_alpha, trail_rgb)
end

local function clear_trail()
  return with_alpha(0, trail_rgb)
end

local function decay_for(distance)
  if distance <= 1 then
    return decay_slow
  end
  local t = math.min((distance - 1) / (workspace_count - 2), 1)
  return decay_slow + (decay_fast - decay_slow) * t
end

local function frames(seconds)
  return math.max(1, math.floor(seconds * frame_rate + 0.5))
end

local function span_geometry(lo, hi)
  local left = slot_x[lo] + slot_pad - total_width
  local right = slot_x[hi] + slot_pad + slot_box - total_width
  return left, right - left
end

-- The mark sits after the last workspace. padding_left pulls its left edge
-- over a slot; padding_right returns that width so the title does not move.
-- lo and hi are the slots the body currently covers. A resting mark is lo == hi.
local function cursor_place(lo, hi, icon_color, body_color, align, icon_string)
  local left, width = span_geometry(lo, hi)
  return {
    padding_left = left,
    padding_right = -left - width,
    icon = {
      string = icon_string,
      color = icon_color,
      align = align,
      width = width,
    },
    background = {
      color = body_color,
      height = body_height,
      corner_radius = body_height / 2,
    },
  }
end

sbar.add("event", "aerospace_workspace_change")

local workspaces = {}
local head
local focused_id
local move_generation = 0
local moving = false

local function place_cursor(lo, hi, icon_color, body_color, align, icon_string)
  head:set(cursor_place(lo, hi, icon_color, body_color, align, icon_string))
end

-- Sketchybar rounds every animated number independently with (1-s)*a+s*b+0.5
-- truncated toward zero. On a negative padding_left that reads 1px too far
-- right, and padding_right no longer cancels it, nudging window_title. Drive
-- the layout as integer frames instead: padding_left + icon.width +
-- padding_right stays exactly 0 on every frame. padding_left is set, never
-- handed to sbar.animate. Timing still uses `frames` at 60Hz with tanh easing.
local function math_tanh(x)
  local e = math.exp(2 * x)
  return (e - 1) / (e + 1)
end

local function round_int(value)
  return math.floor(value + 0.5)
end

local function lerp_int(a, b, t)
  return round_int(a + (b - a) * t)
end

local function ease_tanh(t)
  local k = 3
  return (math_tanh(k * t) - math_tanh(0)) / (math_tanh(k) - math_tanh(0))
end

local function cursor_frame(left, width, body_color, align)
  head:set({
    padding_left = left,
    padding_right = -left - width,
    icon = { width = width, align = align, color = dot_color() },
    background = {
      color = body_color,
      height = body_height,
      corner_radius = body_height / 2,
    },
  })
end

local function animate_cursor(generation, from, to, frame_count, on_done)
  frame_count = math.max(1, frame_count)
  local step
  step = function(frame)
    if generation ~= move_generation then
      return
    end
    local t = frame_count <= 1 and 1 or (frame / frame_count)
    local e = ease_tanh(math.min(math.max(t, 0), 1))
    local left = lerp_int(from.left, to.left, e)
    local width = lerp_int(from.width, to.width, e)
    local body = lerp_int(from.body, to.body, e)
    cursor_frame(left, width, body, to.align)
    if frame < frame_count then
      sbar.delay(1 / frame_rate, function() step(frame + 1) end)
    elseif on_done then
      on_done()
    end
  end
  step(0)
end

-- Digits stay glyphs. The focused one is only hidden, instantly, once the
-- mark is sitting on it. Nothing here is passed through sbar.animate.
local function show_digits(hidden)
  for id, workspace in pairs(workspaces) do
    workspace:set({
      icon = { color = id == hidden and with_alpha(0, 0xffffff) or colors.white },
    })
  end
end

local function recolor_if_resting()
  if moving or not head or not focused_id then
    return
  end
  local destination = tonumber(focused_id)
  if not destination then
    return
  end
  place_cursor(destination, destination, dot_color(), clear_trail(), "center", shapes[destination].active)
end

-- Reread Scene's theme file. Recolor only at rest so a poll cannot fight the trail.
local function refresh_theme()
  local text = read_file(theme_file)
  if text == theme_stamp then
    return
  end
  theme_stamp = text
  local accent = accent_from(text)
  if accent == dot_rgb and accent == trail_rgb then
    return
  end
  dot_rgb = accent
  trail_rgb = accent
  theme_generation = theme_generation + 1
  recolor_if_resting()
end

local function apply_focus(focused)
  focused = trim(focused)
  local destination = tonumber(focused)
  if not destination or not workspaces[focused] then
    return
  end

  local origin = focused_id and tonumber(focused_id) or nil
  focused_id = focused

  if not origin or origin == destination then
    moving = false
    show_digits(focused)
    place_cursor(destination, destination, dot_color(), clear_trail(), "center", shapes[destination].active)
    return
  end

  move_generation = move_generation + 1
  local generation = move_generation
  local distance = math.abs(destination - origin)
  local decay = decay_for(distance)
  local stretch_frames = frames(decay * 0.42)
  local settle_frames = frames(decay * 0.58)
  -- The head sticks to the leading edge. The body is the trail behind it.
  local align = destination > origin and "right" or "left"
  local lo = math.min(origin, destination)
  local hi = math.max(origin, destination)

  -- Uncover the digit the mark is leaving. The destination digit stays until
  -- the head arrives, so it does not vanish ahead of the trail.
  moving = true
  local theme_at_move = theme_generation
  show_digits(nil)
  head:set({ icon = { string = shapes[destination].active } })

  local origin_left, origin_width = span_geometry(origin, origin)
  local stretch_left, stretch_width = span_geometry(lo, hi)
  local dest_left, dest_width = span_geometry(destination, destination)

  local stretch_from = {
    left = origin_left,
    width = origin_width,
    body = clear_trail(),
    align = align,
  }
  local stretch_to = {
    left = stretch_left,
    width = stretch_width,
    body = trail_color(),
    align = align,
  }
  local settle_to = {
    left = dest_left,
    width = dest_width,
    body = clear_trail(),
    align = align,
  }

  animate_cursor(generation, stretch_from, stretch_to, stretch_frames)

  -- Lua timer instead of `sbar.exec("sleep ...")`: a workspace switch no
  -- longer spawns two shell processes just to wait for the animation.
  sbar.delay(stretch_frames / frame_rate, function()
    if generation ~= move_generation then
      return
    end
    show_digits(focused)
    animate_cursor(generation, stretch_to, settle_to, settle_frames)
    sbar.delay(settle_frames / frame_rate, function()
      if generation ~= move_generation then
        return
      end
      moving = false
      -- A theme change during the move is applied once the tail has caught up.
      -- Same colors skip the extra set, which would nudge the window title.
      if theme_generation ~= theme_at_move then
        recolor_if_resting()
      end
    end)
  end)
end

sbar.add("item", "apple", {
  position = "left",
  padding_left = 0,
  padding_right = 0,
  icon = {
    string = apple_icon,
    font = apple_font,
    color = colors.white,
    align = "center",
    width = apple_slot,
    padding_left = pad,
    padding_right = pad,
  },
  label = { drawing = false },
  background = { drawing = false },
})

for sid = 1, workspace_count do
  local id = tostring(sid)
  local workspace = sbar.add("item", "workspace." .. id, {
    position = "left",
    padding_left = 0,
    padding_right = 0,
    icon = {
      string = shapes[sid].idle,
      font = glyph_font,
      color = colors.white,
      align = "center",
      width = slot_widths[sid],
      padding_left = slot_pad,
      padding_right = slot_pad,
    },
    label = { drawing = false },
    background = { drawing = false },
  })

  workspace:subscribe("mouse.clicked", function(env)
    if env.BUTTON == "left" then
      sbar.exec("aerospace workspace " .. id)
    end
  end)

  workspaces[id] = workspace
end

refresh_theme()

local rest = cursor_place(1, 1, with_alpha(0, trail_rgb), with_alpha(0, trail_rgb), "center", shapes[1].active)
rest.position = "left"
-- The theme file only changes when Scene rewrites it, and system_woke refreshes
-- it too. A 2-minute poll keeps the accent current without a wakeup every 30s.
rest.update_freq = 120
rest.icon.font = glyph_font
rest.icon.padding_left = 0
rest.icon.padding_right = 0
rest.label = { drawing = false }
head = sbar.add("item", "workspace.cursor", rest)

head:subscribe({ "routine", "system_woke" }, function()
  refresh_theme()
end)

workspaces["1"]:subscribe("aerospace_workspace_change", function(env)
  apply_focus(env.FOCUSED_WORKSPACE)
end)

sbar.exec("aerospace list-workspaces --focused", function(focused)
  apply_focus(focused)
end)
