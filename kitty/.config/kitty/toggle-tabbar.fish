#!/usr/bin/env fish
# Toggle kitty's tab bar for every running kitty instance.
# Flag file present = bar hidden. Works via remote control
# (kitty.conf sets allow_remote_control and listen_on).
set -l flag $HOME/.cache/kitty-tabbar-hidden
set -l val 1
if test -e $flag
    rm -f $flag
else
    mkdir -p (dirname $flag)
    touch $flag
    set val 9999
end
for sock in $TMPDIR/kitty-*.sock
    kitty @ --to "unix:$sock" load-config -o tab_bar_min_tabs=$val 2>/dev/null
end
