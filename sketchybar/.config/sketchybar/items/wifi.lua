local sbar = require("sketchybar")
local layout = require("default")

local connected_icon = utf8.char(0xf05a9)
local disconnected_icon = utf8.char(0xf05aa)

local last_icon

local wifi = sbar.add("item", "wifi", {
  position = "right",
  padding_left = layout.right_spacing,
  padding_right = layout.right_spacing,
  -- wifi_change and system_woke cover real transitions. This tick is only a
  -- safety net, so it can be very slow: each one spawns ipconfig and sometimes
  -- networksetup. The icon is a two-state connect/disconnect marker, so half
  -- an hour of drift on a missed event costs nothing.
  update_freq = 1800,
  background = { drawing = false },
  icon = {
    font = {
      family = "JetBrainsMono Nerd Font",
      style = "Regular",
      size = 14.0,
    },
  },
  label = {
    drawing = false,
    font = {
      family = "JetBrainsMono Nerd Font",
      style = "Regular",
      size = 14.0,
    },
  },
})

local function trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function apply(ssid)
  ssid = trim(ssid)
  local connected = ssid ~= "" and not ssid:find("not associated", 1, true)
  local icon = connected and connected_icon or disconnected_icon
  -- The routine tick only exists as a fallback; skip the redraw when the
  -- icon has not changed, which is almost every tick.
  if icon == last_icon then
    return
  end
  last_icon = icon
  wifi:set({
    padding_left = layout.right_spacing,
    padding_right = layout.right_spacing,
    icon = { string = icon },
  })
end

local function read_ssid(callback)
  sbar.exec("ipconfig getsummary en0 2>/dev/null", function(output, code)
    local ssid = ""
    if code == 0 and type(output) == "string" then
      ssid = trim(output:match(" SSID : ([^\n]*)"))
    end
    if ssid ~= "" then
      callback(ssid)
      return
    end

    -- ipconfig omits the SSID when Wi-Fi is off or macOS hides it.
    -- networksetup is cheap; system_profiler took seconds per call.
    sbar.exec("networksetup -getairportnetwork en0 2>/dev/null", function(result, fallback_code)
      if fallback_code ~= 0 or type(result) ~= "string" then
        callback("")
        return
      end
      callback(trim(result:match("Current Wi-Fi Network: ([^\n]*)")))
    end)
  end)
end

local function update(env)
  -- wifi_change has not included the SSID since macOS Sonoma.
  local info = env and trim(env.INFO) or ""
  if env and env.SENDER == "wifi_change" and info ~= "" then
    apply(info)
    return
  end
  read_ssid(apply)
end

wifi:subscribe({ "routine", "wifi_change", "system_woke" }, update)
update()
