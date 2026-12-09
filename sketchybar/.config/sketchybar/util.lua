local sbar = require("sketchybar")

local M = {}

M.FONT = "FantasqueSansM Nerd Font"

function M.font(size)
  return { family = M.FONT, style = "Bold", size = size }
end

function M.trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

function M.shell_quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

function M.read_file(path)
  local file = io.open(path, "r")
  if not file then return "" end
  local text = file:read("*a") or ""
  file:close()
  return text
end

function M.file_size(path)
  local file = io.open(path, "rb")
  if not file then return 0 end
  local size = file:seek("end") or 0
  file:close()
  return size
end

-- Right-side popup panels (battery/clock/wifi) share one skin.
function M.popup_bg(radius)
  return {
    color = 0xee181825,
    border_color = 0x30ffffff,
    border_width = 1,
    corner_radius = radius or 8,
  }
end

-- Debounced popup hide: cancel() on (re-)entry, schedule() on exit.
-- Returns cancel, schedule.
function M.hide_debounce(item, delay)
  local generation = 0
  local function cancel()
    generation = generation + 1
  end
  local function schedule()
    generation = generation + 1
    local gen = generation
    sbar.delay(delay, function()
      if gen == generation then
        item:set({ popup = { drawing = false } })
      end
    end)
  end
  return cancel, schedule
end

-- Scene accent from the kitty theme file Scene rewrites. Returns an
-- rgb int (0xRRGGBB) or fallback when unreadable.
local theme_file = os.getenv("HOME") .. "/.config/kitty/scene-theme.conf"

function M.accent_rgb(fallback)
  local text = M.read_file(theme_file)
  local hex = text:match("active_border_color%s+#(%x%x%x%x%x%x)")
    or text:match("active_tab_background%s+#(%x%x%x%x%x%x)")
    or text:match("^%s*cursor%s+#(%x%x%x%x%x%x)")
  if not hex then return fallback end
  return tonumber(hex, 16)
end

function M.accent_hex(fallback)
  local rgb = M.accent_rgb(nil)
  if not rgb then return fallback end
  return string.format("%06x", rgb)
end

return M
