#!/usr/bin/env fish
# Save current kitty session with a custom name
# Usage: save-named-session.fish <name>
# If no name is provided, prompts for one using kitty ask

set -l here (status dirname)
set -l sessions_dir $HOME/.config/kitty/sessions
set -l dotfiles_sessions $HOME/dotfiles/kitty/.config/kitty/sessions

# Ensure sessions directory exists
mkdir -p $sessions_dir $dotfiles_sessions

# Get session name
if test (count $argv) -gt 0
    set -l session_name $argv[1]
else
    # Use kitty ask to prompt for session name
    set session_name (kitty + kitten ask \
        --type=line \
        --title="Save Session" \
        --message="Enter a name for this session:" \
        --prompt="Name: "
    )
    
    # Clean the name (remove special chars)
    set session_name (string replace -r '[^a-zA-Z0-9_-]' '-' $session_name)
    set session_name (string replace -r '--+' '-' $session_name)
    set session_name (string trim -c - $session_name)
    
    # If empty or cancelled, exit
    if test -z "$session_name"
        echo "Session save cancelled"
        exit 0
    end
end

# Add .conf extension
set -l filename "$session_name.conf"

# Save to both locations (config dir and dotfiles)
set -l session_file "$dotfiles_sessions/$filename"

# Use the existing save-session.fish logic but save to a specific file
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

set -l tmp_json (mktemp)
set -l output (mktemp)

for target in $targets
    if kitty @ --to $target ls > $tmp_json 2>/dev/null
        if python3 $here/ls-to-session.py < $tmp_json > $output 2>/dev/null
            # We got valid output, copy to the session file
            cp $output $session_file
            echo "Session saved as: $filename"
            exit 0
        end
    end
end

rm -f $tmp_json $output
echo "Failed to save session"
exit 1
