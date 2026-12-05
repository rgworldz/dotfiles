#!/usr/bin/env fish
# Kitty session saver daemon: snapshots the newest running kitty instance
# every 10 seconds. Runs under launchd (com.rg8.kitty-session-saver), so it
# is independent of kitty's lifecycle and cannot die with a tab.
set -l here (status dirname)
while true
    if ls $TMPDIR/kitty-*.sock >/dev/null 2>&1
        fish $here/save-session.fish
    end
    sleep 10
end
