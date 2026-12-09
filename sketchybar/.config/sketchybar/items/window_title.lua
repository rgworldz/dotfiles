local sbar = require("sketchybar")
local util = require("util")

local icon_cache_dir = os.getenv("HOME") .. "/.config/sketchybar/icon_cache"

local function compact_name(value)
	value = util.trim(value)
	local next_character = utf8.offset(value, 49)
	if next_character then
		return value:sub(1, next_character - 1) .. "…"
	end
	return value
end

local function safe_name(app_name)
	return (app_name:gsub("[^%w_%-]", ""))
end

os.execute("mkdir -p " .. util.shell_quote(icon_cache_dir))

local window_title = sbar.add("item", "window_title", {
	position = "left",
	icon = { drawing = false },
	label = { padding_left = 6 },
	background = { drawing = false },
})

local app_generation = 0
local current_app = ""
local last_label

local function show(app_name, icon_path)
	last_label = app_name
	window_title:set({
		drawing = true,
		icon = { drawing = false },
		label = {
			string = app_name,
			padding_left = icon_path and 38 or 6,
			padding_right = icon_path and 8 or 0,
		},
		background = icon_path and {
			drawing = true,
			height = 24,
			corner_radius = 4,
			color = 0x00000000,
			image = { string = icon_path, scale = 0.52, drawing = true },
		} or {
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
			callback(tonumber(util.trim(result)) or 0)
		end
	)
end

local function ensure_icon(app_name, callback)
	local accent = util.accent_hex("fe6ab9")
	local safe = safe_name(app_name)
	local icon_path = icon_cache_dir .. "/" .. safe .. "-" .. accent .. ".png"
	local raw_path = icon_cache_dir .. "/" .. safe .. "-raw.png"
	if util.file_size(icon_path) > 0 then
		callback(icon_path)
		return
	end

	local script = "POSIX path of (path to application "
		.. '"'
		.. app_name:gsub("\\", "\\\\"):gsub('"', '\\"')
		.. '")'
	sbar.exec("osascript -e " .. util.shell_quote(script) .. " 2>/dev/null", function(app_path, code)
		app_path = util.trim(app_path)
		if code ~= 0 or app_path == "" then
			callback(nil)
			return
		end

		local resources = app_path .. "/Contents/Resources"
		local icon_cmd = "plist="
			.. util.shell_quote(app_path .. "/Contents/Info.plist")
			.. "; resources="
			.. util.shell_quote(resources)
			.. "; icon_file=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' \"$plist\" 2>/dev/null || /usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' \"$plist\" 2>/dev/null || true)"
			.. "; icon_file=${icon_file%.icns}"
			.. '; if [ -n "$icon_file" ] && [ -f "$resources/$icon_file.icns" ]; then printf \'%s\\n\' "$resources/$icon_file.icns"; exit 0; fi'
			.. '; for candidate in AppIcon app icon ApplicationIcon; do if [ -f "$resources/$candidate.icns" ]; then printf \'%s\\n\' "$resources/$candidate.icns"; exit 0; fi; done'
			.. "; find "
			.. util.shell_quote(resources)
			.. " -name '*.icns' -type f ! -path '*/MyLibraries/*' -print -quit 2>/dev/null"
		sbar.exec(icon_cmd, function(icns, find_code)
			icns = util.trim(icns)
			if find_code ~= 0 or icns == "" then
				callback(nil)
				return
			end

			local sips_cmd = "sips -s format png -Z 48 "
				.. util.shell_quote(icns)
				.. " --out "
				.. util.shell_quote(raw_path)
				.. " >/dev/null 2>&1"
			sbar.exec(sips_cmd, function()
				if util.file_size(raw_path) == 0 then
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
					.. util.shell_quote(tint_script)
					.. " "
					.. util.shell_quote(raw_path)
					.. " "
					.. util.shell_quote(icon_path)
					.. " "
					.. util.shell_quote(accent)
					.. " 2>/dev/null"
				sbar.exec(tint_cmd, function()
					if util.file_size(icon_path) > 0 then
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
			show(app_name, icon_path)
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
