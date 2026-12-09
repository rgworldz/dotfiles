local sbar = require("sketchybar")
local colors = require("colors")
local layout = require("default")

local connected_icon = utf8.char(0xf0928)
local disconnected_icon = utf8.char(0xf092d)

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
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 17.0,
		},
	},
	label = {
		drawing = false,
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 14.0,
		},
	},
	popup = {
		align = "center",
		background = {
			color = 0xee181825,
			border_color = 0x30ffffff,
			border_width = 1,
			corner_radius = 8,
		},
	},
})

local wifi_popup = sbar.add("item", "wifi.popup", {
	position = "popup." .. wifi.name,
	icon = { drawing = false },
	label = {
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 12.0,
		},
		color = colors.white,
		padding_left = 10,
		padding_right = 8,
	},
	background = { drawing = false },
})

local wifi_settings = sbar.add("item", "wifi.settings", {
	position = "popup." .. wifi.name,
	-- Fixed width so the hover highlight spans the full menu width
	-- instead of shrinking to the text.
	width = 200,
	padding_left = 0,
	padding_right = 0,
	icon = {
		string = utf8.char(0xf013),
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 11.0,
		},
		color = colors.white,
		align = "center",
		width = 20,
		padding_left = 8,
		padding_right = 4,
	},
	label = {
		string = "Network Settings…",
		font = {
			family = "FantasqueSansM Nerd Font",
			style = "Bold",
			size = 11.0,
		},
		color = colors.white,
		padding_right = 12,
	},
	background = { height = 20, corner_radius = 6, color = 0x00000000 },
})

local function trim(value)
	return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

local function shell_quote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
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
	-- Padding never changes after init; only push the icon glyph.
	wifi:set({ icon = { string = icon } })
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

-- Hover popup: active network only + a Network Settings entry. One exec
-- chain per hover. The connected SSID is redacted without a Location
-- permission, so the name is inferred from the CoreWLAN scan (via the
-- swift interpreter helper): the entry on the interface channel with
-- RSSI closest to the interface's own RSSI. Hide uses the battery
-- debounce pattern.
local wifi_hide_generation = 0

local function wifi_cancel_hide()
	wifi_hide_generation = wifi_hide_generation + 1
end

local function wifi_schedule_hide()
	wifi_hide_generation = wifi_hide_generation + 1
	local generation = wifi_hide_generation
	sbar.delay(0.5, function()
		if generation == wifi_hide_generation then
			wifi:set({ popup = { drawing = false } })
		end
	end)
end

local function open_network_settings()
	wifi:set({ popup = { drawing = false } })
	sbar.exec("open 'x-apple.systempreferences:com.apple.preference.network'")
end

local wifi_scan_source = (os.getenv("CONFIG_DIR") or (os.getenv("HOME") .. "/.config/sketchybar"))
	.. "/helpers/wifi_scan.swift"
local wifi_bin = "/tmp/sketchybar-wifi-scan"

-- Compile the cur-only binary once (fast path below). The full scan stays
-- on the swift interpreter: a compiled binary gets no scan results (no
-- Location attribution), but channel/RSSI need no permission.
local function ensure_wifi_bin()
	os.execute(
		"test " .. shell_quote(wifi_bin) .. " -nt " .. shell_quote(wifi_scan_source)
			.. " || /usr/bin/swiftc -o " .. shell_quote(wifi_bin) .. " " .. shell_quote(wifi_scan_source) .. " 2>/dev/null"
	)
end
ensure_wifi_bin()
local wifi_bin_ok = io.open(wifi_bin, "r") ~= nil

-- Connected-network name cache: inference from a scan is good for an
-- hour on the same channel, and lets hovers paint instantly while the
-- background scan refreshes it.
local wifi_cache_path = "/tmp/sketchybar-wifi-cache"
local wifi_cache = { name = nil, chan = nil, ts = 0 }
do
	local f = io.open(wifi_cache_path, "r")
	if f then
		for line in f:lines() do
			local k, v = line:match("^([^=]+)=(.*)$")
			if k == "name" then
				wifi_cache.name = v
			elseif k == "chan" then
				wifi_cache.chan = tonumber(v)
			elseif k == "ts" then
				wifi_cache.ts = tonumber(v) or 0
			end
		end
		f:close()
	end
end

local function save_wifi_cache()
	local f = io.open(wifi_cache_path, "w")
	if f then
		f:write("name=" .. (wifi_cache.name or "") .. "\n")
		f:write("chan=" .. (wifi_cache.chan or "") .. "\n")
		f:write("ts=" .. wifi_cache.ts .. "\n")
		f:close()
	end
end

local function parse_scan(out)
	local ip, power = "", ""
	local cur, nets = {}, {}
	for line in tostring(out or ""):gmatch("[^\n]+") do
		local kind, rest = line:match("^([^|]+)|(.*)$")
		if kind == "ip" then
			ip = rest
		elseif kind == "power" then
			power = rest
		elseif kind == "cur" then
			local r, c, b = rest:match("^(-?%d+)|(%d+)|(%d+)")
			cur = { rssi = tonumber(r), chan = tonumber(c), band = tonumber(b) }
		elseif kind == "net" then
			local ssid, r, c = rest:match("^(.+)|(-?%d+)|(%d+)$")
			if ssid then
				nets[#nets + 1] = { ssid = ssid, rssi = tonumber(r), chan = tonumber(c) }
			end
		end
	end
	return ip, power, cur, nets
end

local function infer_name(cur, nets)
	local best, best_diff
	for _, net in ipairs(nets) do
		if cur.chan and net.chan == cur.chan then
			local diff = math.abs(net.rssi - (cur.rssi or 0))
			if not best_diff or diff < best_diff then
				best, best_diff = net.ssid, diff
			end
		end
	end
	if best_diff and best_diff <= 10 then
		return best
	end
	return nil
end

local wifi_scan_in_flight = false

local function wifi_show_popup()
	wifi_cancel_hide()
	wifi:set({ popup = { drawing = true } })

	-- Instant paint from cache (same channel is re-checked below once the
	-- fresh channel arrives; a stale-channel name is replaced then).
	local cache_fresh = wifi_cache.name and (os.time() - wifi_cache.ts) < 3600
	wifi_popup:set({ label = { string = cache_fresh and wifi_cache.name or "Scanning…" } })

	-- Fast exec: IP + power + binary cur line (~0.15s). Without the binary
	-- (compile failed), fall back to the interpreter full scan in one go.
	local fast_tail = wifi_bin_ok and (shell_quote(wifi_bin) .. " cur")
		or ("/usr/bin/swift " .. shell_quote(wifi_scan_source))
	local script = "printf 'ip|%s\\n' \"$(ipconfig getifaddr en0 2>/dev/null)\"; "
		.. "printf 'power|%s\\n' \"$(networksetup -getairportpower en0 2>/dev/null | awk '{print $NF}')\"; "
		.. fast_tail .. " 2>/dev/null"

	sbar.exec(script, function(out)
		local ip, power, cur, nets = parse_scan(out)

		if power ~= "On" then
			wifi_popup:set({ label = { string = "Wi-Fi is off" } })
			return
		end

		-- Fallback path already scanned: infer inline, done.
		if #nets > 0 then
			local name = infer_name(cur, nets)
			if name then
				wifi_cache = { name = name, chan = cur.chan, ts = os.time() }
				save_wifi_cache()
			end
			wifi_popup:set({ label = { string = name or "Connected" } })
			return
		end

		local name = (cache_fresh and wifi_cache.chan == cur.chan) and wifi_cache.name or "Connected"
		wifi_popup:set({ label = { string = name } })

		-- Background scan: refreshes the name cache for the next hover.
		-- Its cur line is re-read at scan time, so inference stays honest
		-- even if details were painted from an older channel.
		if not wifi_scan_in_flight then
			wifi_scan_in_flight = true
			sbar.exec("/usr/bin/swift " .. shell_quote(wifi_scan_source) .. " 2>/dev/null", function(scan_out)
				wifi_scan_in_flight = false
				local _, _, scan_cur, scan_nets = parse_scan(scan_out)
				local inferred = infer_name(scan_cur, scan_nets)
				if inferred then
					wifi_cache = { name = inferred, chan = scan_cur.chan, ts = os.time() }
					save_wifi_cache()
					if scan_cur.chan == cur.chan then
						wifi_popup:set({ label = { string = inferred } })
					end
				end
			end)
		end
	end)
end

wifi:subscribe("mouse.entered", wifi_show_popup)
wifi:subscribe("mouse.exited", wifi_schedule_hide)
wifi:subscribe("mouse.exited.global", wifi_schedule_hide)
wifi:subscribe("mouse.clicked", function()
	wifi:set({ popup = { drawing = "toggle" } })
end)

wifi_popup:subscribe("mouse.entered", wifi_cancel_hide)
wifi_popup:subscribe({ "mouse.exited", "mouse.exited.global" }, wifi_schedule_hide)
wifi_popup:subscribe("mouse.clicked", open_network_settings)

wifi_settings:subscribe("mouse.entered", function()
	wifi_cancel_hide()
	wifi_settings:set({ background = { color = 0x33ffffff } })
end)
wifi_settings:subscribe({ "mouse.exited", "mouse.exited.global" }, function()
	wifi_settings:set({ background = { color = 0x00000000 } })
	wifi_schedule_hide()
end)
wifi_settings:subscribe("mouse.clicked", open_network_settings)

update()
