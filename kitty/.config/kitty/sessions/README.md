# Kitty Session Management

This directory contains saved kitty sessions that can be loaded via the session selector popup.

## Features

### Session Selector (Leader Key)
- Press `Ctrl+Space` to open a popup menu showing all available sessions
- Select a session to launch it in a new kitty OS window
- Sessions are automatically discovered from:
  - `~/.config/kitty/sessions/` (symlinked from dotfiles)
  - `~/.config/kitty/last-session.conf` (auto-saved session)

### Save Named Sessions
- Press `Ctrl+Shift+S` to save the current session with a custom name
- A popup will prompt you for a session name
- The session will be saved to the sessions directory

### Auto-Save
- The existing `saver-daemon.fish` automatically saves the last session every 10 seconds
- This is restored automatically on kitty launch via `startup_session` in kitty.conf

## How It Works

1. **Session Files**: Each session is stored as a `.conf` file containing kitty session commands
   - Example: `work.conf`, `coding.conf`, etc.
   - Format: `new_tab`, `layout`, `launch` commands

2. **Session Selector Script**: `launch-session-selector.sh`
   - Lists all `.conf` files in the sessions directory
   - Uses `kitty + kitten ask --type=choices` to show a popup menu
   - Launches the selected session in a new window

3. **Session Saver Script**: `save-named-session.fish`
   - Uses `kitty @ ls` to get the current state
   - Converts it to session format using `ls-to-session.py`
   - Saves to a named file in the sessions directory

## Usage

### Load a Saved Session
1. Press `Ctrl+Space`
2. A popup will appear with all available sessions
3. Press the highlighted letter or use arrow keys to select
4. Press Enter to launch the session in a new window

### Save Current Session
1. Press `Ctrl+Shift+S`
2. Enter a name for the session in the popup
3. The session will be saved and available for future loading

### Manual Session Management
- Place `.conf` files in this directory to add them to the selector
- Delete `.conf` files to remove them from the selector
- The `last-session.conf` in the parent directory is always included

## Example Session Files

A session file might look like this:
```
new_tab
layout fat
launch --cwd=/Users/rg8/projects/myapp fish
new_tab
layout fat
launch --cwd=/Users/rg8 fish
```

This creates 2 tabs, the first with a specific working directory.

## Key Mappings

| Key | Action |
|-----|--------|
| `Ctrl+Space` | Open session selector popup |
| `Ctrl+Shift+S` | Save current session with custom name |
| `Alt+T` | New tab (existing) |
| `Alt+W` | Close tab (existing) |

## Notes

- The session selector uses `kitty + kitten ask` which creates a popup window
- Sessions are loaded in new OS windows, not in the current window
- The `allow_remote_control yes` setting in kitty.conf is required for the remote control features
- The `listen_on` socket setting enables communication with kitty instances
