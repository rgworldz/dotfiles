#!/usr/bin/env fish
# Snapshot kitty's tabs (titles, layout, cwd) into a kitty session file,
# restored at launch via startup_session in kitty.conf.
#
# The snapshot must never degrade, so:
#   - only the richest reachable kitty instance (most windows) is snapshot;
#     a stray one-tab test kitty cannot overwrite the real session
#   - a new snapshot replaces the old one only if it has at least as many
#     windows, so closing tabs before quitting does not shrink what the
#     next launch restores
set -l here (status dirname)
set -l out $HOME/.config/kitty/last-session.conf
set -l best (mktemp)
set -l cand (mktemp)
set -l tmp_json (mktemp)
set -l best_n 0
set -l best_t 0

set -l targets
if set -q KITTY_LISTEN_ON
    set targets $KITTY_LISTEN_ON
else
    for sock in $TMPDIR/kitty-*.sock
        if test -S $sock
            set -a targets unix:$sock
        end
    end
end

for target in $targets
    if not kitty @ --to $target ls > $tmp_json 2>/dev/null
        continue
    end
    if not python3 $here/ls-to-session.py < $tmp_json > $cand 2>/dev/null
        continue
    end
    set -l n (grep -c '^launch ' $cand 2>/dev/null)
    if test -z "$n"
        set n 0
    end
    set -l t (path mtime (string replace 'unix:' '' $target) 2>/dev/null; or echo 0)
    if test $n -gt $best_n; or begin
            test $n -eq $best_n; and test $t -gt $best_t
        end
        set best_n $n
        set best_t $t
        mv $cand $best
        set cand (mktemp)
    end
end

set -l cur 0
if test -f $out
    set -l c (grep -c '^launch ' $out 2>/dev/null)
    if test -n "$c"
        set cur $c
    end
end

if test $best_n -gt 0 -a $best_n -ge $cur
    mv $best $out
end

rm -f $tmp_json $cand $best
