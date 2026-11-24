local sbar = require("sketchybar")

local connected_icon = utf8.char(0xf05a9)
local disconnected_icon = utf8.char(0xf05aa)

local wifi = sbar.add("item", "wifi", {
  position = "right",
  update_freq = 10,
  background = { drawing = false },
  label = { drawing = false },
  padding_left = 6,
  padding_right = 6,
})

local function trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function apply(ssid)
  ssid = trim(ssid)
  local connected = ssid ~= "" and not ssid:find("not associated", 1, true)
  wifi:set({
    icon = { string = connected and connected_icon or disconnected_icon },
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

    local fallback = "system_profiler SPAirPortDataType 2>/dev/null"
      .. " | awk '/Current Network Information:/{getline; print}'"
      .. " | sed 's/^[[:space:]]*//;s/:$//'"
    sbar.exec(fallback, function(result, fallback_code)
      if fallback_code ~= 0 or type(result) ~= "string" then
        callback("")
        return
      end
      callback(result)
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
