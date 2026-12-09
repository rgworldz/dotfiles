-- Foreground ("white") is the Scene theme accent, read at load time from
-- the same file the workspaces widget polls, so the whole bar matches the
-- theme instead of a fixed white. Falls back to white if unreadable.
local util = require("util")

return {
  white = 0xff000000 + util.accent_rgb(0xffffff),
  bar_bg = 0x88101218,
  bar_border = 0x33ffffff,
  item_bg = 0x20ffffff,
}
