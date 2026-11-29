local sbar = require("sketchybar")

local icon_cache_dir = os.getenv("HOME") .. "/.config/sketchybar/icon_cache"

local function shell_quote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function trim(value)
	return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function compact_title(value)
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
	-- The watcher handles kitty panes and front_app_switched handles everything
	-- else. This routine tick is only a fallback for browser tabs and a dead
	-- watcher; a 120s cadence is plenty — tab titles are slow-moving and the
	-- 60s watchdog already restarts a dead kitty watcher within a minute.
	update_freq = 120,
	icon = { drawing = false },
	label = { padding_left = 6 },
	background = { drawing = false },
})

local app_generation = 0
local title_generation = 0
local current_app = ""
local last_label
local browser_cache = {}
local front_app_path = "/tmp/sketchybar-front-app"

local function publish_front_app(app_name)
	local file = io.open(front_app_path, "w")
	if not file then
		return
	end
	file:write(app_name or "")
	file:close()
end

-- Any browser, not a named list. The bundle either advertises itself as an
-- authentication-session browser (Safari, Helium), ships a Chromium
-- framework (Ardia and other forks), or claims html plus http.
local function bundle_path_for(app_name)
	if app_name == "" or app_name:find("/", 1, true) then
		return nil
	end
	local home = os.getenv("HOME") or ""
	local roots = {
		"/Applications/",
		"/System/Applications/",
		"/System/Applications/Utilities/",
	}
	if home ~= "" then
		table.insert(roots, 2, home .. "/Applications/")
	end
	for _, root in ipairs(roots) do
		local path = root .. app_name .. ".app"
		local plist = io.open(path .. "/Contents/Info.plist", "rb")
		if plist then
			plist:close()
			return path
		end
	end
	return nil
end

local function suffix_names_app(app_name, suffix)
	suffix = trim(suffix):lower()
	local app = trim(app_name):lower()
	if app == "" or suffix == "" then
		return false
	end
	if suffix == app or suffix == app .. " browser" or suffix == app .. " web browser" then
		return true
	end
	return #suffix > #app and suffix:sub(-#app) == app and suffix:sub(-#app - 1, -#app - 1) == " "
end

local function strip_browser_suffix(app_name, title)
	title = trim(title)
	if title == "" then
		return ""
	end
	local best_at = 0
	local best_body
	local best_suffix
	for _, sep in ipairs({ " — ", " – ", " - " }) do
		local start_at = 1
		while true do
			local found, finish = title:find(sep, start_at, true)
			if not found then
				break
			end
			if found >= best_at then
				best_at = found
				best_body = title:sub(1, found - 1)
				best_suffix = title:sub(finish + 1)
			end
			start_at = found + 1
		end
	end
	if best_body and suffix_names_app(app_name, best_suffix) then
		local stripped = trim(best_body)
		if stripped ~= "" then
			return stripped
		end
	end
	return title
end

local function focused_window_command()
	return "aerospace list-windows --focused --format "
		.. shell_quote("%{app-name}\t%{window-title}")
		.. " 2>/dev/null || true"
end

local function browser_probe_command(app_path_setup)
	return app_path_setup
		.. [[
app_path=${app_path%/}
if [ -z "$app_path" ] || [ ! -f "$app_path/Contents/Info.plist" ]; then
  printf '0\n'
  exit 0
fi
plist="$app_path/Contents/Info.plist"
frameworks="$app_path/Contents/Frameworks"
is_browser=0
if plutil -extract ASWebAuthenticationSessionWebBrowserSupportCapabilities.IsSupported raw -o - "$plist" 2>/dev/null | grep -qx true; then
  is_browser=1
fi
if [ "$is_browser" -eq 0 ] && [ -d "$frameworks" ]; then
  hit=$(find "$frameworks" -maxdepth 1 -iname '*chromium framework*' -print -quit 2>/dev/null)
  if [ -n "$hit" ]; then
    is_browser=1
  fi
fi
if [ "$is_browser" -eq 0 ] && plutil -extract CFBundleDocumentTypes json -o - "$plist" 2>/dev/null | grep -q 'public.html' && plutil -extract CFBundleURLTypes json -o - "$plist" 2>/dev/null | grep -Eq '"https?"'; then
  is_browser=1
fi
if [ "$is_browser" -ne 1 ]; then
  printf '0\n'
  exit 0
fi
printf '1\n'
]]
		.. focused_window_command()
		.. "\n"
end

local function title_from_focused_line(app_name, line)
	local focused_app, title = tostring(line or ""):match("^(.-)\t(.*)$")
	if not focused_app then
		return nil
	end
	focused_app = trim(focused_app)
	title = trim(title)
	if focused_app ~= app_name or title == "" then
		return nil
	end
	title = strip_browser_suffix(app_name, title)
	if title == "" then
		return nil
	end
	return compact_title(title)
end

local function apply_browser_probe(app_name, result, code, callback)
	if code ~= 0 then
		callback(app_name)
		return
	end
	local flag, rest = tostring(result or ""):match("^([01])\n(.*)")
	if flag == "0" then
		browser_cache[app_name] = false
		callback(app_name)
		return
	end
	if flag ~= "1" then
		callback(app_name)
		return
	end
	browser_cache[app_name] = true
	local line = (rest or ""):match("^[^\n]*") or ""
	callback(title_from_focused_line(app_name, line) or app_name)
end

local function resolve_browser_title(app_name, callback)
	if browser_cache[app_name] == false then
		callback(app_name)
		return
	end
	if browser_cache[app_name] then
		sbar.exec(focused_window_command(), function(result, code)
			if code ~= 0 then
				callback(app_name)
				return
			end
			local line = tostring(result or ""):match("^[^\n]*") or ""
			callback(title_from_focused_line(app_name, line) or app_name)
		end)
		return
	end

	local bundle = bundle_path_for(app_name)
	local command
	if bundle then
		command = browser_probe_command("app_path=" .. shell_quote(bundle) .. "\n")
	else
		local script = 'POSIX path of (path to application "'
			.. app_name:gsub("\\", "\\\\"):gsub('"', '\\"')
			.. '")'
		command = browser_probe_command(
			"app_path=$(osascript -e " .. shell_quote(script) .. " 2>/dev/null)\n"
		)
	end
	sbar.exec(command, function(result, code)
		apply_browser_probe(app_name, result, code, callback)
	end)
end

local function resolve_title(app_name, callback)
	local normalized = app_name:lower()
	local command

	if normalized == "kitty" then
		local temp_dir = trim(os.getenv("TMPDIR")):gsub("/+$", "")
		local home = trim(os.getenv("HOME"))
		if temp_dir ~= "" then
			local kitty_cmd = [[if command -v kitty >/dev/null 2>&1; then command -v kitty; else printf '%s' '/Applications/kitty.app/Contents/MacOS/kitty'; fi]]
			local jq_cmd = [[if command -v jq >/dev/null 2>&1; then command -v jq; elif [ -x /opt/homebrew/bin/jq ]; then printf '%s' /opt/homebrew/bin/jq; else printf '%s' /usr/local/bin/jq; fi]]
			local focused_window = [[
[.[] | select(.is_focused == true) | .tabs[]? | select(.is_active == true) | .windows[]? | select(.is_focused == true)][0] as $window
| if $window == null then empty
  else
    ($window.cwd // $window.env.PWD // "") as $cwd
    | ($window.foreground_processes // []) as $processes
    | (($processes | map((.cmdline // []) | join(" ")) | join(" ")) + " " + ($window.last_reported_cmdline // "")) as $commands
    | if (($commands | ascii_downcase | contains("codex")) and ($window.at_prompt != true)) then "Codex"
      elif ($processes | length) > 0 then
    ($processes | max_by(.pid)) as $process
    | (($process.cmdline // []) | map(tostring)) as $cmdline
    | (($cmdline[0] // "") | split("/") | last | ascii_downcase | sub("^-+"; "")) as $name
    | if ($name == "fish" or $name == "zsh" or $name == "bash" or $name == "sh" or $name == "dash" or $name == "ksh" or $name == "tcsh" or $name == "csh" or $name == "nu" or $name == "login") then (if $cwd == $home then "~" elif ($home != "" and ($cwd | startswith($home + "/"))) then "~" + $cwd[($home | length):] else $cwd end)
      elif $name == "node" or $name == "python" or $name == "python3" then (($cmdline[1] // $name) | split("/") | last)
      elif $name != "" then $name
      elif $cwd != "" then (if $cwd == $home then "~" elif ($home != "" and ($cwd | startswith($home + "/"))) then "~" + $cwd[($home | length):] else $cwd end)
      else $window.title // empty
      end
      elif $cwd != "" then (if $cwd == $home then "~" elif ($home != "" and ($cwd | startswith($home + "/"))) then "~" + $cwd[($home | length):] else $cwd end)
      else $window.title // empty
      end
  end
]]
			command = "kitty_bin=$( "
				.. kitty_cmd
				.. "); jq_bin=$( "
				.. jq_cmd
				.. "); if [ -x \"$kitty_bin\" ] && [ -x \"$jq_bin\" ]; then for socket in $(find "
				.. shell_quote(temp_dir)
				.. " -maxdepth 1 -type s -name 'kitty-*.sock' -print 2>/dev/null); do title=$(\"$kitty_bin\" @ --to \"unix:$socket\" ls 2>/dev/null | \"$jq_bin\" -r --arg home "
				.. shell_quote(home)
				.. " "
				.. shell_quote(focused_window)
				.. "); if [ -n \"$title\" ]; then printf '%s\\n' \"$title\"; exit 0; fi; done; fi"
		end
		if not command then
			callback(app_name)
			return
		end
	else
		resolve_browser_title(app_name, callback)
		return
	end

	sbar.exec(command, function(title, code)
		title = compact_title(title)
		if code == 0 and title ~= "" then
			callback(title)
		else
			callback(app_name)
		end
	end)
end

local function show_with_icon(display_name, icon_path)
	-- Single :set() — the split call was two IPC redraws per app switch.
	last_label = display_name
	window_title:set({
		drawing = true,
		icon = { drawing = false },
		label = {
			string = display_name,
			padding_left = 32,
			padding_right = 8,
		},
		background = {
			drawing = true,
			height = 20,
			corner_radius = 4,
			color = 0x00000000,
			image = {
				string = icon_path,
				scale = 0.42,
				drawing = true,
			},
		},
	})
end

local function show_without_icon(display_name)
	last_label = display_name
	window_title:set({
		drawing = true,
		icon = { drawing = false },
		label = {
			string = display_name,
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
	-- One exec instead of two: the focused workspace is only needed to ask
	-- aerospace for its window count, so resolve it in the same shell.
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
	local icon_path = icon_cache_dir .. "/" .. safe_name(app_name) .. ".png"
	if file_size(icon_path) > 0 then
		callback(icon_path)
		return
	end

	local script = "POSIX path of (path to application "
		.. '"'
		.. app_name:gsub("\\", "\\\\"):gsub('"', '\\"')
		.. '"'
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

-- Workspace changes only control visibility. Kitty pane switches are not app
-- switches, so kitty_focus_watch.py triggers kitty_pane as the pane changes.
-- The 120s routine tick remains a fallback for browser tabs and a dead watcher.
local function update_visibility()
	with_window_count(function(count)
		window_title:set({ drawing = count > 0 })
	end)
end

local function refresh_title()
	local app_name = current_app
	if app_name == "" then
		return
	end
	-- Non-browsers stay on the app name. Unknown apps are probed once.
	if app_name:lower() ~= "kitty" and browser_cache[app_name] == false then
		return
	end

	title_generation = title_generation + 1
	local generation = title_generation
	resolve_title(app_name, function(display_name)
		if generation ~= title_generation or current_app ~= app_name then
			return
		end
		if display_name == last_label then
			return
		end
		last_label = display_name
		window_title:set({ label = { string = display_name } })
	end)
end

local function update_app(app_name)
	app_name = trim(app_name)
	if app_name == "" then
		return
	end

	current_app = app_name
	publish_front_app(app_name)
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

		resolve_title(app_name, function(display_name)
			if generation ~= app_generation then
				return
			end
			ensure_icon(app_name, function(icon_path)
				if generation ~= app_generation then
					return
				end
				if icon_path then
					show_with_icon(display_name, icon_path)
				else
					show_without_icon(display_name)
				end
			end)
		end)
	end)
end

sbar.add("event", "kitty_pane")

-- Cached by watch_focus_watcher. The routine tick uses this to skip a kitty
-- title lookup; the watchdog refreshes it once a minute.
local watcher_ok = false

window_title:subscribe({ "front_app_switched", "aerospace_workspace_change", "routine", "kitty_pane" }, function(env)
	if env.SENDER == "aerospace_workspace_change" then
		update_visibility()
	elseif env.SENDER == "kitty_pane" then
		-- The watcher already resolved the title, so a pane switch does not wait
		-- on another kitty @ ls. Routine ticks still resolve it themselves.
		if current_app:lower() ~= "kitty" then
			return
		end
		local title = compact_title(trim(env.TITLE or ""))
		if title == "" then
			refresh_title()
			return
		end
		if title == last_label then
			return
		end
		last_label = title
		window_title:set({ label = { string = title } })
	elseif env.SENDER == "routine" then
		-- Kitty panes are already tracked by the watcher. This tick refreshes
		-- browser tabs, and kitty only if that watcher has died. Liveness is
		-- cached from the 60s watchdog, so a healthy kitty session spawns nothing.
		if current_app:lower() == "kitty" and watcher_ok then
			return
		end
		refresh_title()
	else
		update_app(env.INFO)
	end
end)

local focus_pid_path = "/tmp/sketchybar-kitty-focus.pid"
local focus_script = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
	.. "/helpers/kitty_focus_watch.py"

local function read_focus_pid()
	local pid_file = io.open(focus_pid_path, "r")
	if not pid_file then
		return nil
	end
	local pid = pid_file:read("*n")
	pid_file:close()
	return pid
end

local function ensure_focus_watcher()
	local kitty_bin = "/Applications/kitty.app/Contents/MacOS/kitty"
	if file_size(kitty_bin) == 0 then
		return
	end
	-- The bracket keeps this pkill from matching its own command line.
	os.execute("pkill -f '[k]itty_focus_watch.py' 2>/dev/null")
	-- run_name is required: runpy defaults the module name to "<run_path>", so the
	-- file's __main__ guard would never run.
	local code = "import runpy; runpy.run_path("
		.. string.format("%q", focus_script)
		.. ', run_name="__main__")'
	sbar.exec("exec " .. shell_quote(kitty_bin) .. " +runpy " .. shell_quote(code))
end

-- One async probe instead of two blocking os.execute calls. Probing with
-- kill -0 plus ps every 30s was itself a steady stream of shell wakeups.
local function check_focus_watcher(callback)
	local pid = read_focus_pid()
	if not pid then
		callback(false)
		return
	end
	-- A zombie still answers kill -0, and sketchybar does not always reap it,
	-- so also require a state that does not start with Z. Empty output (the
	-- process vanished between the two commands) fails the grep as well.
	sbar.exec(
		"kill -0 "
			.. string.format("%d", pid)
			.. " 2>/dev/null && ps -o stat= -p "
			.. string.format("%d", pid)
			.. " 2>/dev/null | grep -q '^[^Z]'",
		function(_, code)
			callback(code == 0)
		end
	)
end

local function watch_focus_watcher()
	check_focus_watcher(function(alive)
		watcher_ok = alive
		if not alive then
			ensure_focus_watcher()
		end
	end)
	-- The 30s routine tick falls back to a direct title lookup if the watcher
	-- dies, so a 60s liveness check recovers quickly without a spawn every 30s.
	sbar.delay(60, watch_focus_watcher)
end

ensure_focus_watcher()
-- sbar.exec is async, so the pid file is not there yet. Checking immediately
-- would start a second watcher.
sbar.delay(5, watch_focus_watcher)

sbar.exec(
	[[aerospace list-windows --focused --json 2>/dev/null | /opt/homebrew/bin/jq -r '.[0]["app-name"] // empty']],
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
