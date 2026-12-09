#!/bin/zsh
# Browser-tab fallback for OmniWM Now Playing.
#
# OmniWM's Now Playing adapter stops (3 retries, then media off) when the
# system feed reports duration=inf, which is what YouTube/Kick livestreams
# report. When ctx.data.media is empty, the now-playing component reads the
# file this script writes. Spawned (throttled) by media-island's render.
# Output: key=value lines, written atomically.

setopt no_nomatch
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

OUT="${TMPDIR:-/tmp}/omniwm-media-fallback.txt"
TMP="${OUT}.tmp.$$"

mr_playing() {
    # Real play/pause state from MediaRemote playbackRate (livestreams omit
    # isPlaying; browser JS probe is usually off). Echoes 1/0, fails if unknown.
    local out rate title
    out=$(timeout 8 swift "$HOME/.config/omniwm/bin/nowplaying-rate.swift" 2>/dev/null)
    rate=$(print -r -- "$out" | head -n 1)
    title=$(print -r -- "$out" | sed -n '2p')
    [[ -z "$title" || "$rate" == "-1" || -z "$rate" ]] && return 1
    awk -v r="$rate" 'BEGIN{exit !(r > 0)}' && print -r -- 1 || print -r -- 0
}

emit() {
    local ts=$(date +%s)
    # Override static/probe playing state with MediaRemote rate when available.
    if [[ -n "$1" ]]; then
        local mr=""
        mr=$(mr_playing) && [[ -n "$mr" ]] && set -- "$1" "$2" "$3" "$4" "$mr" "$6" "$7"
    fi
    {
        print -r -- "title=$1"
        print -r -- "artist=$2"
        print -r -- "app=$3"
        print -r -- "bundle=$4"
        print -r -- "playing=$5"
        print -r -- "live=$6"
        print -r -- "url=$7"
        print -r -- "ts=${ts}"
    } > "$TMP" && mv -f "$TMP" "$OUT"
    # Publish to OmniWM shell vars (ctx.data.vars) for the now-playing widget.
    if [[ -n "$1" ]]; then
        omniwmctl shell set media_fb_title "$1" >/dev/null 2>&1
        omniwmctl shell set media_fb_artist "$2" >/dev/null 2>&1
        omniwmctl shell set media_fb_app "$3" >/dev/null 2>&1
        omniwmctl shell set media_fb_bundle "$4" >/dev/null 2>&1
        omniwmctl shell set media_fb_playing "$5" >/dev/null 2>&1
        omniwmctl shell set media_fb_live "$6" >/dev/null 2>&1
        omniwmctl shell set media_fb_ts "${ts}" >/dev/null 2>&1
    else
        for k in title artist app bundle playing live ts; do
            omniwmctl shell unset "media_fb_${k}" >/dev/null 2>&1
        done
    fi
}

clean_title() {
    local t="$1"
    if [[ $t =~ '^\([0-9]+\)\ (.*)$' ]]; then
        t="${match[1]}"
    fi
    t="${t% - YouTube Music}"
    t="${t% - YouTube}"
    print -r -- "$t"
}

app_running() {
    # Never `tell application` a non-running app: AppleScript would launch it.
    pgrep -f "$1" >/dev/null 2>&1
}

chromium_fetch() {
    # $1 = literal app name, $2 = bundle id, $3 = running-process pattern
    local app="$1" bundle="$2" result title rest url probe playing live artist=""
    app_running "$3" || return 1
    result=$(osascript <<AS 2>/dev/null
tell application "${app}"
	set candidate to ""
	repeat with w in windows
		repeat with t in tabs of w
			set u to URL of t
			if u contains "youtube.com/watch" or u contains "kick.com/" then
				set ti to title of t
				set probe to ""
				try
					set probe to execute t javascript "(()=>{const v=document.querySelector('video');return v?[v.paused?'0':'1',isFinite(v.duration)?'0':'1'].join(','):''})()"
				end try
				set rec to ti & (character id 31) & u & (character id 31) & probe
				if probe starts with "1" then
					return rec
				else if candidate is "" then
					set candidate to rec
				end if
			end if
		end repeat
	end repeat
	return candidate
end tell
AS
)
    [[ -z "$result" ]] && return 1
    result="${result//$'\x1f'/|}"
    probe="${result##*|}"; rest="${result%|*}"
    url="${rest##*|}"; title="${rest%|*}"
    playing="${probe%%,*}"; live="${probe##*,}"
    [[ "$playing" != "0" && "$playing" != "1" ]] && playing=1
    [[ "$live" != "0" && "$live" != "1" ]] && live=0
    title=$(clean_title "$title")
    if [[ "$url" == *"kick.com/"* ]]; then
        artist="${url#*kick.com/}"; artist="${artist%%/*}"
        [[ "$artist" == "watch" ]] && artist=""
    fi
    emit "$title" "$artist" "$app" "$bundle" "$playing" "$live" "$url"
}

chromium_fetch "Helium" "net.imput.helium" "Helium.app/Contents/MacOS/Helium" && exit 0
chromium_fetch "Google Chrome" "com.google.Chrome" "Google Chrome.app/Contents/MacOS/Google Chrome" && exit 0

result=""
if app_running "Safari.app/Contents/MacOS/Safari"; then
result=$(osascript <<'AS' 2>/dev/null
tell application "Safari"
	repeat with w in windows
		repeat with t in tabs of w
			set u to URL of t
			if u contains "youtube.com/watch" or u contains "kick.com/" then
				set ti to name of t
				set probe to ""
				try
					set probe to do JavaScript "(()=>{const v=document.querySelector('video');return v?[v.paused?'0':'1',isFinite(v.duration)?'0':'1'].join(','):''})()" in t
				end try
				return ti & (character id 31) & u & (character id 31) & probe
			end if
		end repeat
	end repeat
end tell
return ""
AS
)
fi
if [[ -n "$result" ]]; then
    result="${result//$'\x1f'/|}"
    probe="${result##*|}"; rest="${result%|*}"
    url="${rest##*|}"; title="${rest%|*}"
    playing="${probe%%,*}"; live="${probe##*,}"
    [[ "$playing" != "0" && "$playing" != "1" ]] && playing=1
    [[ "$live" != "0" && "$live" != "1" ]] && live=0
    title=$(clean_title "$title")
    emit "$title" "" "Safari" "com.apple.Safari" "$playing" "$live" "$url"
    exit 0
fi

emit "" "" "" "" 0 0 ""
