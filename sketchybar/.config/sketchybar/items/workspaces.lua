local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")
local util = require("util")

-- One inset for the apple and every workspace. Item padding is 0 so the
-- default item margin is not added again, and focus changes do not resize
-- the row the way the old pill highlight did.
local pad = layout.spacing

-- OmniWM `duskline` dots, transplanted to the 34pt SketchyBar bar: markers
-- are drawn item backgrounds, not glyphs. Focused is a 19px accent pill,
-- occupied a filled 7px dot, empty a hollow 7px ring (1px border only).
-- Total slot width never changes: icon.width is the marker width and the
-- item's own padding insets it inside the 24px slot, so neighbours and the
-- window title never move on a switch. (background.padding would instead
-- expand the item's advance and shift the next slot.)
local dot_size = 7
local focused_len = 19
local slot_width = 24
local dot_pad_left = 8 -- (24 - 7) / 2, floored; right pad takes the odd pixel
local focused_pad_left = 2 -- (24 - 19) / 2, floored

local occupied_color = 0x8cffffff -- OmniWM foreground/0.55
local empty_border = 0x73ffffff -- OmniWM foreground/0.45

-- The mono apple is shrunk into one cell, so the logo uses the full nerd
-- glyph. 21pt keeps the logo clearly larger than the 15pt digits: ink is
-- ~15px tall against ~11 for a digit. 14 is the glyph box at 21pt, and the
-- slot is that box plus the same inset as the digits.
local apple_font = util.font(21.0)
local apple_slot = 14 + pad * 2

-- Font Awesome apple.
local apple_icon = utf8.char(0xF179)

-- The focused pill and jelly trail use the Scene accent, not a fixed white.
-- Scene rewrites scene-theme.conf; active_border_color is the same color it
-- puts on the window border. Decay is 0.12s on a far jump and 0.25s adjacent.
-- The trail stretches from the old dot, then settles onto the new one, at
-- constant opacity like OmniWM's trail bar (no fade-in pulse mid-stretch).
local accent_rgb = 0xffffff
local theme_generation = 0
local decay_fast = 0.12
local decay_slow = 0.25
-- Manual steps at 120Hz: finer than SketchyBar's native 60Hz animation
-- steps, and on a 60Hz display the doubled steps simply halve the jump
-- size between rendered frames.
local frame_rate = 120
local trail_alpha = 0xe0
local body_height = dot_size

local function with_alpha(alpha, rgb)
  return alpha * 16777216 + rgb
end

local function decay_for(distance)
  if distance <= 1 then
    return decay_slow
  end
  local t = math.min((distance - 1) / 2, 1)
  return decay_slow + (decay_fast - decay_slow) * t
end

local function frames(seconds)
  return math.max(1, math.floor(seconds * frame_rate + 0.5))
end

-- Dot rect for a slot. lo/hi span from the lo dot's left edge to the hi
-- dot's right edge. A resting trail is lo == hi (one 6px dot).
local function span_geometry(lo, hi)
  local left = (lo - 1) * slot_width + dot_pad_left - 4 * slot_width
  local width = (hi - lo) * slot_width + dot_size
  return left, width
end

sbar.add("event", "aerospace_workspace_change")

local workspaces = {}
local occupied = { false, false, false, false }
local static_state = {}
local head
local apple_item
local focused_id
local move_generation = 0
local moving = false

-- Sketchybar rounds every animated number independently with (1-s)*a+s*b+0.5
-- truncated toward zero. On a negative padding_left that reads 1px too far
-- right, and padding_right no longer cancels it, nudging window_title. Drive
-- the layout as integer frames instead: padding_left + icon.width +
-- padding_right stays exactly 0 on every frame. padding_left is set, never
-- handed to sbar.animate. Timing uses `frames` at 120Hz.
--
-- Easing is easeInOutCubic, OmniWM's trail curve: zero velocity at both
-- ends of each phase, so the leading edge decelerates into the destination
-- instead of lunging (the old tanh k=3 started at ~3x average velocity)
-- and the trailing edge leaves just as gently.
local function lerp_int(a, b, t)
  return math.floor(a + (b - a) * t + 0.5)
end

local function ease_in_out(t)
  if t < 0.5 then
    return 4 * t * t * t
  end
  local u = -2 * t + 2
  return 1 - (u * u * u) / 2
end

local function cursor_frame(left, width, body_color)
  head:set({
    padding_left = left,
    padding_right = -left - width,
    icon = { string = "", width = width, color = 0 },
    background = {
      color = body_color,
      height = body_height,
      corner_radius = body_height / 2,
    },
  })
end

local function place_cursor(lo, hi, body_color)
  local left, width = span_geometry(lo, hi)
  cursor_frame(left, width, body_color)
end

local function animate_cursor(generation, from, to, frame_count, on_done)
  frame_count = math.max(1, frame_count)
  local step
  step = function(frame)
    if generation ~= move_generation then
      return
    end
    local t = frame_count <= 1 and 1 or (frame / frame_count)
    local e = ease_in_out(math.min(math.max(t, 0), 1))
    local left = lerp_int(from.left, to.left, e)
    local width = lerp_int(from.width, to.width, e)
    local body = lerp_int(from.body, to.body, e)
    cursor_frame(left, width, body)
    if frame < frame_count then
      sbar.delay(1 / frame_rate, function() step(frame + 1) end)
    elseif on_done then
      on_done()
    end
  end
  step(0)
end

-- Static drawn marker per state. Focused shows the accent pill immediately
-- (OmniWM does the same: the destination marker is pill-shaped while its
-- trail settles over it), so the trail head never causes an appearance pop.
local function ws_marker(id)
  local marker_pad = dot_pad_left
  local marker_right = slot_width - dot_size - dot_pad_left
  local marker_len = dot_size
  local fill = 0
  local border = empty_border
  local border_width = 1
  if id == focused_id then
    marker_pad = focused_pad_left
    marker_right = slot_width - focused_len - focused_pad_left
    marker_len = focused_len
    fill = with_alpha(0xff, accent_rgb)
    border = with_alpha(0, accent_rgb)
    border_width = 0
  elseif occupied[id] then
    fill = occupied_color
    border = occupied_color
    border_width = 0
  end
  return {
    padding_left = marker_pad,
    padding_right = marker_right,
    icon = { width = marker_len, padding_left = 0, padding_right = 0 },
    background = {
      color = fill,
      border_color = border,
      border_width = border_width,
      height = dot_size,
      corner_radius = dot_size / 2,
    },
  }
end

local function apply_static_states()
  for id = 1, 4 do
    local key = (id == focused_id and "focused" or (occupied[id] and "occupied" or "empty"))
      .. ":" .. accent_rgb
    if static_state[id] ~= key then
      static_state[id] = key
      workspaces[tostring(id)]:set(ws_marker(id))
    end
  end
end

-- Reread Scene's theme file. Recolor only at rest so a poll cannot fight
-- the trail; a change mid-move is applied when the trail settles.
local function refresh_theme()
  local accent = util.accent_rgb(accent_rgb)
  if accent == accent_rgb then
    return
  end
  accent_rgb = accent
  theme_generation = theme_generation + 1
  apple_item:set({ icon = { color = with_alpha(0xff, accent_rgb) } })
  if not moving then
    apply_static_states()
  end
end

-- Occupied = workspace has at least one window. One exec; refresh is
-- event-driven (workspace change, front app switch, wake) with the 120s
-- routine poll as backstop. No sub-30s polling.
local function refresh_occupied()
  sbar.exec("aerospace list-windows --all --format '%{workspace}'", function(out)
    local seen = {}
    for line in tostring(out or ""):gmatch("[^\n]+") do
      local id = tonumber(util.trim(line))
      if id then
        seen[id] = true
      end
    end
    for id = 1, 4 do
      occupied[id] = seen[id] == true
    end
    if not moving then
      apply_static_states()
    end
  end)
end

local function apply_focus(focused)
  local destination = tonumber(util.trim(focused))
  if not destination or not workspaces[tostring(destination)] then
    return
  end

  local origin = focused_id
  focused_id = destination

  if not origin or origin == destination then
    moving = false
    apply_static_states()
    place_cursor(destination, destination, with_alpha(0, accent_rgb))
    return
  end

  move_generation = move_generation + 1
  local generation = move_generation
  local distance = math.abs(destination - origin)
  local decay = decay_for(distance)
  local stretch_frames = frames(decay * 0.42)
  local settle_frames = frames(decay * 0.58)
  local lo = math.min(origin, destination)
  local hi = math.max(origin, destination)

  moving = true
  local theme_at_move = theme_generation
  apply_static_states()

  local origin_left, origin_width = span_geometry(origin, origin)
  local stretch_left, stretch_width = span_geometry(lo, hi)
  local dest_left, dest_width = span_geometry(destination, destination)

  -- Body color is constant across both phases (no fade), so the lerp
  -- between equal endpoints collapses to one captured value.
  local trail = with_alpha(trail_alpha, accent_rgb)
  local stretch_from = { left = origin_left, width = origin_width, body = trail }
  local stretch_to = { left = stretch_left, width = stretch_width, body = trail }
  local settle_to = { left = dest_left, width = dest_width, body = trail }

  cursor_frame(stretch_from.left, stretch_from.width, stretch_from.body)
  -- Chain phases by completion callback, not wall-clock timers: a timer
  -- set for settle_frames/frame_rate races the last animation step (delay
  -- slack accumulates over chained steps), which could leave the trail
  -- head visible at rest or cut a phase boundary short.
  animate_cursor(generation, stretch_from, stretch_to, stretch_frames, function()
    if generation ~= move_generation then
      return
    end
    animate_cursor(generation, stretch_to, settle_to, settle_frames, function()
      if generation ~= move_generation then
        return
      end
      moving = false
      place_cursor(destination, destination, with_alpha(0, accent_rgb))
      -- A theme change during the move is applied once the tail has
      -- caught up; the static-state cache skips sets that change nothing.
      if theme_generation ~= theme_at_move then
        apply_static_states()
      end
    end)
  end)
end

apple_item = sbar.add("item", "apple", {
  position = "left",
  padding_left = 0,
  -- One extra spacing unit of air between the apple and workspace 1.
  padding_right = pad,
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

for sid = 1, 4 do
  local id = tostring(sid)
  local workspace = sbar.add("item", "workspace." .. id, {
    position = "left",
    padding_left = dot_pad_left,
    padding_right = slot_width - dot_size - dot_pad_left,
    icon = {
      string = "",
      color = 0,
      align = "center",
      width = dot_size,
      padding_left = 0,
      padding_right = 0,
    },
    label = { drawing = false },
    background = {
      color = 0,
      border_color = empty_border,
      border_width = 1,
      height = dot_size,
      corner_radius = dot_size / 2,
    },
  })

  workspace:subscribe("mouse.clicked", function(env)
    if env.BUTTON == "left" then
      sbar.exec("aerospace workspace " .. id)
    end
  end)

  workspaces[id] = workspace
end

refresh_theme()
refresh_occupied()

local rest_left, rest_width = span_geometry(1, 1)
head = sbar.add("item", "workspace.cursor", {
  position = "left",
  -- The theme file only changes when Scene rewrites it, and system_woke
  -- refreshes it too. A 2-minute poll keeps the accent (and, as a backstop,
  -- the occupied state) current without a wakeup every 30s.
  update_freq = 120,
  padding_left = rest_left,
  padding_right = -rest_left - rest_width,
  icon = { string = "", color = 0, align = "center", width = rest_width },
  label = { drawing = false },
  background = {
    color = with_alpha(0, accent_rgb),
    height = body_height,
    corner_radius = body_height / 2,
  },
})

head:subscribe({ "routine", "system_woke" }, function()
  refresh_theme()
  refresh_occupied()
end)

workspaces["1"]:subscribe("aerospace_workspace_change", function(env)
  apply_focus(env.FOCUSED_WORKSPACE)
end)

workspaces["1"]:subscribe("front_app_switched", function()
  refresh_occupied()
end)

sbar.exec("aerospace list-workspaces --focused", function(focused)
  apply_focus(focused)
end)

-- Apple menu popup: Sleep, Lock Screen, System Settings only.
apple_item:set({
  popup = {
    align = "left",
    background = {
      color = 0xf2181825,
      border_color = 0x33ffffff,
      border_width = 1,
      corner_radius = 10,
    },
  },
})

-- { label, icon codepoint, command }
-- No Restart/Shut Down rows: not wanted (and their handlers were the
-- 2026-12-09 unattended reboot-loop mechanism). Use the real Apple menu.
local apple_actions = {
  { "Sleep", 0xf186, "pmset sleepnow" },
  { "Lock Screen", 0xf023, "osascript -e 'tell application \"System Events\" to keystroke \"q\" using {control down, command down}'" },
  { "System Settings", 0xf013, "open -a 'System Settings'" },
}

local apple_rows = {}
local apple_hover_color = 0x00000000
local apple_cancel_close, apple_schedule_close = util.hide_debounce(apple_item, 0.4)

local function apple_row(name, props)
  local entry = sbar.add("item", name, props)
  table.insert(apple_rows, entry)
  return entry
end

for i, action in ipairs(apple_actions) do
  local entry = apple_row("apple.menu" .. i, {
    position = "popup.apple",
    padding_left = 0,
    padding_right = 0,
    icon = {
      string = utf8.char(action[2]),
      font = util.font(13.0),
      color = colors.white,
      align = "center",
      width = 16,
      padding_left = 10,
      padding_right = 6,
    },
    label = {
      string = action[1],
      font = util.font(12.0),
      color = colors.white,
      padding_left = 2,
      padding_right = 14,
    },
    background = {
      height = 24,
      corner_radius = 6,
      color = 0x00000000,
    },
  })
  entry:subscribe("mouse.entered", function()
    apple_cancel_close()
    entry:set({ background = { color = apple_hover_color } })
  end)
  entry:subscribe({ "mouse.exited", "mouse.exited.global" }, function()
    entry:set({ background = { color = 0x00000000 } })
    apple_schedule_close()
  end)
  entry:subscribe("mouse.clicked", function()
    apple_item:set({ popup = { drawing = false } })
    sbar.exec(action[3])
  end)
end

apple_item:subscribe("mouse.clicked", function()
  -- Reset any stale hover highlight, then toggle.
  apple_hover_color = with_alpha(0x38, accent_rgb)
  apple_cancel_close()
  for _, row in ipairs(apple_rows) do
    row:set({ background = { color = 0x00000000 } })
  end
  apple_item:set({ popup = { drawing = "toggle" } })
end)

-- Close when the cursor leaves the menu, or when focus moves elsewhere
-- (clicking another app/window, or switching workspace by keyboard).
apple_item:subscribe("mouse.entered", apple_cancel_close)
apple_item:subscribe({ "mouse.exited", "mouse.exited.global" }, apple_schedule_close)
apple_item:subscribe({ "front_app_switched", "aerospace_workspace_change" }, function()
  apple_cancel_close()
  apple_item:set({ popup = { drawing = false } })
end)
