#!/bin/bash
# Session selector for kitty
# This script is designed to be called from a kitty key mapping
# It uses kitty's ask kitten to show a popup menu of sessions

CONFIG_DIR="$HOME/.config/kitty"
SESSIONS_DIR="$CONFIG_DIR/sessions"
DOTFILES_SESSIONS="$HOME/dotfiles/kitty/.config/kitty/sessions"

# Collect all session files (avoid duplicates from dotfiles vs symlink)
SESSION_FILES=()

# Add sessions from dotfiles
if [ -d "$DOTFILES_SESSIONS" ]; then
    for file in "$DOTFILES_SESSIONS"/*.conf; do
        [ -f "$file" ] && SESSION_FILES+=("$(realpath "$file")")
    done
fi

# Add sessions from config dir
if [ -d "$SESSIONS_DIR" ]; then
    for file in "$SESSIONS_DIR"/*.conf; do
        [ -f "$file" ] && SESSION_FILES+=("$(realpath "$file")")
    done
fi

# Remove duplicates while preserving order
declare -A SEEN
TMP_FILES=()
for f in "${SESSION_FILES[@]}"; do
    if [[ -z "${SEEN[$f]+x}" ]]; then
        SEEN[$f]=1
        TMP_FILES+=("$f")
    fi
done
SESSION_FILES=("${TMP_FILES[@]}")
unset SEEN TMP_FILES

# Add last-session.conf
if [ -f "$CONFIG_DIR/last-session.conf" ]; then
    SESSION_FILES+=("$(realpath "$CONFIG_DIR/last-session.conf")")
fi

if [ ${#SESSION_FILES[@]} -eq 0 ]; then
    echo "No saved sessions found"
    exit 1
fi

# Build choices for kitty ask
CHOICES=()
for file in "${SESSION_FILES[@]}"; do
    BASENAME=$(basename "$file")
    # Remove .conf extension
    NAME=${BASENAME%.conf}
    # Use first letter as key
    FIRST_CHAR=${NAME:0:1}
    CHOICES+=("$FIRST_CHAR:$NAME")
done

# Use kitty + kitten ask (not @) to show the popup in the current instance
SELECTED=$(kitty + kitten ask \
    --type=choices \
    --title="Select Session" \
    --message="Choose a session to load:" \
    $(printf '%s\n' "${CHOICES[@]}" | sed 's/^/--choice=/'))

# Extract just the name (after the colon)
SELECTED_NAME=$(echo "$SELECTED" | cut -d: -f2-)

# Find the corresponding file
SELECTED_FILE=""
for file in "${SESSION_FILES[@]}"; do
    BASENAME=$(basename "$file")
    NAME=${BASENAME%.conf}
    if [ "$NAME" = "$SELECTED_NAME" ]; then
        SELECTED_FILE="$file"
        break
    fi
done

if [ -n "$SELECTED_FILE" ]; then
    # Launch the session in a new OS window
    kitty --session "$SELECTED_FILE" &
    exit 0
else
    echo "Session not found: $SELECTED_NAME"
    exit 1
fi
