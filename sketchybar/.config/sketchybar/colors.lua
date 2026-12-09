-- Foreground ("white") is the Scene theme accent, read at load time from
-- the same file the workspaces widget polls, so the whole bar matches the
-- theme instead of a fixed white. Falls back to white if unreadable.
local theme_file = os.getenv("HOME") .. "/.config/kitty/scene-theme.conf"

local function accent_color()
  local file = io.open(theme_file, "r")
  if not file then
    return 0xffffffff
  end
  local text = file:read("*a") or ""
  file:close()
  local hex = text:match("active_border_color%s+#(%x%x%x%x%x%x)")
  if not hex then
    return 0xffffffff
  end
  return 0xff000000 + tonumber(hex, 16)
end

return {
  white = accent_color(),
  bar_bg = 0x88101218,
  bar_border = 0x33ffffff,
  item_bg = 0x20ffffff,
}
