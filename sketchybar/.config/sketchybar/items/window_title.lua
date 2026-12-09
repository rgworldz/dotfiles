local sbar = require("sketchybar")

local icon_cache_dir = os.getenv("HOME") .. "/.config/sketchybar/icon_cache"

local function shell_quote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function trim(value)
	return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function compact_name(value)
	value = trim(value)
	local next_character = utf8.offset(value, 49)
	if next_character then
		return value:sub(1, next_character - 1) .. "…"
	end
	return value
end

local function safe_name(app_name)
	return (app_name:gsub("[^%w_%-]", ""))
end

-- Scene accent, same source as the workspaces widget. The tinted-icon
-- cache filename includes it, so a theme change re-tints automatically.
local theme_file = os.getenv("HOME") .. "/.config/kitty/scene-theme.conf"

local function accent_hex()
	local file = io.open(theme_file, "r")
	if not file then
		return "fe6ab9"
	end
	local text = file:read("*a") or ""
	file:close()
	return text:match("active_border_color%s+#(%x%x%x%x%x%x)") or "fe6ab9"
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

local window_title = sbar.add("item", "window_title", {
	position = "left",
	icon = { drawing = false },
	label = { padding_left = 6 },
	background = { drawing = false },
})

local app_generation = 0
local current_app = ""
local last_label

local function show_with_icon(app_name, icon_path)
	last_label = app_name
	window_title:set({
		drawing = true,
		icon = { drawing = false },
		label = {
			string = app_name,
			padding_left = 38,
			padding_right = 8,
		},
		background = {
			drawing = true,
			height = 24,
			corner_radius = 4,
			color = 0x00000000,
			image = {
				string = icon_path,
				scale = 0.52,
				drawing = true,
			},
		},
	})
end

local function show_without_icon(app_name)
	last_label = app_name
	window_title:set({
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
	sbar.exec(
		[[workspace=$(aerospace list-workspaces --focused 2>/dev/null) || exit 1; aerospace list-windows --workspace "$workspace" --count 2>/dev/null]],
		function(result, code)
			if code ~= 0 then
				callback(0)
				return
			end
			callback(tonumber(trim(result)) or 0)
		end
	)
end

local function ensure_icon(app_name, callback)
	local accent = accent_hex()
	local icon_path = icon_cache_dir .. "/" .. safe_name(app_name) .. "-" .. accent .. ".png"
	local raw_path = icon_cache_dir .. "/" .. safe_name(app_name) .. "-raw.png"
	if file_size(icon_path) > 0 then
		callback(icon_path)
		return
	end

	local script = "POSIX path of (path to application "
		.. '"'
		.. app_name:gsub("\\", "\\\\"):gsub('"', '\\"')
		.. '")'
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
			.. '; if [ -n "$icon_file" ] && [ -f "$resources/$icon_file.icns" ]; then printf \'%s\\n\' "$resources/$icon_file.icns"; exit 0; fi'
			.. '; for candidate in AppIcon app icon ApplicationIcon; do if [ -f "$resources/$candidate.icns" ]; then printf \'%s\\n\' "$resources/$candidate.icns"; exit 0; fi; done'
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
				.. shell_quote(raw_path)
				.. " >/dev/null 2>&1"
			sbar.exec(sips_cmd, function()
				if file_size(raw_path) == 0 then
					callback(nil)
					return
				end
				-- Colorize with the Scene accent: luminance becomes the
				-- ramp black -> accent, alpha preserved. SketchyBar has
				-- no native image tint, so this runs at cache-fill time.
				local tint_script = "import sys;from PIL import Image,ImageOps;"
					.. "src,out,hexcol=sys.argv[1:4];"
					.. "rgb=tuple(int(hexcol[i:i+2],16) for i in (0,2,4));"
					.. "im=Image.open(src).convert('RGBA');"
					.. "tinted=ImageOps.colorize(im.convert('L'),(0,0,0),rgb).convert('RGBA');"
					.. "tinted.putalpha(im.getchannel('A'));tinted.save(out)"
				local tint_cmd = "python3 -c "
					.. shell_quote(tint_script)
					.. " "
					.. shell_quote(raw_path)
					.. " "
					.. shell_quote(icon_path)
					.. " "
					.. shell_quote(accent)
					.. " 2>/dev/null"
				sbar.exec(tint_cmd, function()
					if file_size(icon_path) > 0 then
						callback(icon_path)
					else
						callback(nil)
					end
				end)
			end)
		end)
	end)
end

local function update_visibility()
	with_window_count(function(count)
		window_title:set({ drawing = count > 0 })
	end)
end

local function update_app(app_name)
	app_name = compact_name(app_name)
	if app_name == "" then
		return
	end
	if app_name == current_app and app_name == last_label then
		return
	end

	current_app = app_name
	app_generation = app_generation + 1
	local generation = app_generation

	with_window_count(function(count)
		if generation ~= app_generation then
			return
		end
		if count == 0 then
			window_title:set({ drawing = false })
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

window_title:subscribe({ "front_app_switched", "aerospace_workspace_change" }, function(env)
	if env.SENDER == "aerospace_workspace_change" then
		update_visibility()
	else
		update_app(env.INFO)
	end
end)

sbar.exec(
	[[aerospace list-windows --focused --json 2>/dev/null | /opt/homebrew/bin/jq -r '.[0]["app-name"] // empty']],
	function(app_name, code)
		if code == 0 then
			update_app(app_name)
		end
	end
)
