local sbar = require("sketchybar")

local headphone_muted = utf8.char(0xf1850)
local headphone_on = utf8.char(0xf184f)
local speaker_muted = utf8.char(0xf0581)
local speaker_low = utf8.char(0xf057f)
local speaker_mid = utf8.char(0xf0580)
local speaker_high = utf8.char(0xf057e)

local volume = sbar.add("item", "volume", {
  position = "right",
  label = { drawing = false },
  background = { drawing = false },
  padding_left = 6,
  padding_right = 6,
})

local level = 0
local muted = false
local headphone = false
local last_state = ""
local state_path = "/tmp/sketchybar-volume-state"
local helper_bin = "/tmp/sketchybar-volume-watch"

local function icon_for()
  if muted or level == 0 then
    return headphone and headphone_muted or speaker_muted
  end
  if headphone then
    return headphone_on
  end
  if level < 40 then
    return speaker_low
  end
  if level < 70 then
    return speaker_mid
  end
  return speaker_high
end

local function apply()
  volume:set({ icon = { string = icon_for() } })
end

local function uses_headphone(source, name)
  if source == "hdpn" then
    return true
  end
  local lower = (name or ""):lower()
  return lower:find("airpod", 1, true) ~= nil
    or lower:find("beats", 1, true) ~= nil
    or lower:find("headphone", 1, true) ~= nil
end

local function read_state()
  local file = io.open(state_path, "r")
  if not file then
    return
  end
  local line = file:read("*l")
  file:close()
  if not line then
    return
  end

  local mute_bit, value, source, name = line:match("^2%s+(%d+)%s+(%d+)%s+(%S+)%s*(.*)$")
  if not mute_bit then
    return
  end

  local signature = mute_bit .. ":" .. value .. ":" .. source .. ":" .. name
  if signature == last_state then
    return
  end
  last_state = signature
  muted = mute_bit == "1"
  level = tonumber(value) or 0
  headphone = uses_headphone(source, name)
  apply()
end

local function watch_state()
  read_state()
  sbar.delay(0.1, watch_state)
end

local function shell_quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function read_pid()
  local pid_file = io.open(state_path .. ".pid", "r")
  if not pid_file then
    return nil
  end
  local pid = pid_file:read("*n")
  pid_file:close()
  return pid
end

local function ensure_watcher()
  local source = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
    .. "/helpers/volume_watch.c"
  os.execute(
    "test "
      .. shell_quote(helper_bin)
      .. " -nt "
      .. shell_quote(source)
      .. " || clang -O2 -framework CoreAudio -framework CoreFoundation -o "
      .. shell_quote(helper_bin)
      .. " "
      .. shell_quote(source)
  )

  -- A helper started before this version keeps writing mute and volume only.
  -- Device changes then look unchanged, so replace it on every config load.
  local pid = read_pid()
  if pid and os.execute("kill -0 " .. pid .. " 2>/dev/null") == true then
    os.execute("kill " .. pid .. " 2>/dev/null")
  end
  sbar.exec("exec " .. shell_quote(helper_bin) .. " " .. shell_quote(state_path))
end

volume:subscribe("volume_change", read_state)
volume:subscribe("system_woke", function()
  last_state = ""
  read_state()
end)
volume:subscribe("mouse.clicked", function(env)
  if env.BUTTON ~= "left" then
    return
  end
  sbar.exec("osascript -e 'set volume output muted not (output muted of (get volume settings))'")
end)

ensure_watcher()
watch_state()
