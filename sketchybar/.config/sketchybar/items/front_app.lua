local sbar = require("sketchybar")

local icon_cache_dir = os.getenv("HOME") .. "/.config/sketchybar/icon_cache"

local function shell_quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function safe_name(app_name)
  return (app_name:gsub("[^%w_%-]", ""))
end

local function file_size(path)
  local file = io.open(path, "rb")
  if not file then
    return 0
  end
  local size = file:seek("end") or 0
  file:close()
  return size
end

os.execute("mkdir -p " .. shell_quote(icon_cache_dir))

local front_app = sbar.add("item", "front_app", {
  position = "left",
  icon = { drawing = false },
  label = { padding_left = 6 },
  background = { drawing = false },
})

local app_generation = 0

local function show_with_icon(app_name, icon_path)
  front_app:set({
    drawing = true,
    icon = { drawing = false },
    label = {
      string = app_name,
      padding_left = 32,
      padding_right = 8,
    },
    background = {
      drawing = true,
      height = 20,
      corner_radius = 4,
      color = 0x00000000,
      image = icon_path,
    },
  })
  front_app:set({
    background = {
      image = {
        scale = 0.42,
        drawing = true,
      },
    },
  })
end

local function show_without_icon(app_name)
  front_app:set({
    drawing = true,
    icon = { drawing = false },
    label = {
      string = app_name,
      padding_left = 6,
      padding_right = 0,
    },
    background = {
      drawing = false,
      image = { drawing = false },
    },
  })
end

local function with_window_count(callback)
  sbar.exec("aerospace list-workspaces --focused 2>/dev/null", function(focused, code)
    if code ~= 0 then
      callback(0)
      return
    end
    local cmd = "aerospace list-windows --workspace "
      .. shell_quote(trim(focused))
      .. " --count 2>/dev/null"
    sbar.exec(cmd, function(result, count_code)
      if count_code ~= 0 then
        callback(0)
        return
      end
      callback(tonumber(trim(result)) or 0)
    end)
  end)
end

local function ensure_icon(app_name, callback)
  local icon_path = icon_cache_dir .. "/" .. safe_name(app_name) .. ".png"
  if file_size(icon_path) > 0 then
    callback(icon_path)
    return
  end

  local script = "POSIX path of (path to application "
    .. '"' .. app_name:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
    .. ")"
  sbar.exec("osascript -e " .. shell_quote(script) .. " 2>/dev/null", function(app_path, code)
    app_path = trim(app_path)
    if code ~= 0 or app_path == "" then
      callback(nil)
      return
    end

    local resources = app_path .. "/Contents/Resources"
    local icon_cmd = "plist="
      .. shell_quote(app_path .. "/Contents/Info.plist")
      .. "; resources="
      .. shell_quote(resources)
      .. "; icon_file=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' \"$plist\" 2>/dev/null || /usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' \"$plist\" 2>/dev/null || true)"
      .. "; icon_file=${icon_file%.icns}"
      .. "; if [ -n \"$icon_file\" ] && [ -f \"$resources/$icon_file.icns\" ]; then printf '%s\\n' \"$resources/$icon_file.icns\"; exit 0; fi"
      .. "; for candidate in AppIcon app icon ApplicationIcon; do if [ -f \"$resources/$candidate.icns\" ]; then printf '%s\\n' \"$resources/$candidate.icns\"; exit 0; fi; done"
      .. "; find "
      .. shell_quote(resources)
      .. " -name '*.icns' -type f ! -path '*/MyLibraries/*' -print -quit 2>/dev/null"
    sbar.exec(icon_cmd, function(icns, find_code)
      icns = trim(icns)
      if find_code ~= 0 or icns == "" then
        callback(nil)
        return
      end

      local sips_cmd = "sips -s format png -Z 48 "
        .. shell_quote(icns)
        .. " --out "
        .. shell_quote(icon_path)
        .. " >/dev/null 2>&1"
      sbar.exec(sips_cmd, function()
        if file_size(icon_path) > 0 then
          callback(icon_path)
        else
          callback(nil)
        end
      end)
    end)
  end)
end

-- Workspace changes only show or hide the item. The label tracks front_app_switched.
local function update_visibility()
  with_window_count(function(count)
    front_app:set({ drawing = count > 0 })
  end)
end

local function update_app(app_name)
  app_name = trim(app_name)
  if app_name == "" then
    return
  end

  app_generation = app_generation + 1
  local generation = app_generation

  with_window_count(function(count)
    if generation ~= app_generation then
      return
    end
    if count == 0 then
      front_app:set({ drawing = false })
      return
    end

    ensure_icon(app_name, function(icon_path)
      if generation ~= app_generation then
        return
      end
      if icon_path then
        show_with_icon(app_name, icon_path)
      else
        show_without_icon(app_name)
      end
    end)
  end)
end

front_app:subscribe({ "front_app_switched", "aerospace_workspace_change" }, function(env)
  if env.SENDER == "aerospace_workspace_change" then
    update_visibility()
  else
    update_app(env.INFO)
  end
end)

sbar.exec(
  [[osascript -e 'tell application "System Events" to get name of first application process whose frontmost is true']],
  function(app_name, code)
    if code == 0 then
      update_app(app_name)
    end
  end
)

sbar.add("item", "spacer", {
  position = "center",
  width = 0,
  background = { drawing = false },
})
