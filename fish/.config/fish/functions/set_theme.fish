function set_theme --description "Switch Kitty theme and Starship palette"
    set -l theme $argv[1]
    set -l palette_name ""
    set -l kitty_theme ""

    # Use $STARSHIP_CONFIG if set, otherwise check common Stow paths
    set -l raw_cfg "$STARSHIP_CONFIG"
    if test -z "$raw_cfg"
        if test -e "$HOME/.config/starship/starship.toml"
            set raw_cfg "$HOME/.config/starship/starship.toml"
        else
            set raw_cfg "$HOME/.config/starship.toml"
        end
    end
    set -l starship_cfg (realpath "$raw_cfg")

    switch "$theme"
        case nord
            set palette_name nord
            set kitty_theme Nord
        case catppuccin-mocha catppuccin_mocha mocha
            set palette_name catppuccin_mocha
            set kitty_theme Catppuccin-Mocha
        case '*'
            echo "Usage: set_theme <nord|catppuccin-mocha>"
            return 1
    end

    if kitten themes --reload-in=all "$kitty_theme"
        if test -f "$starship_cfg"
            sed -i '' -E "s/^palette = \".*\"/palette = \"$palette_name\"/" "$starship_cfg"
        end
        echo "Switched to $kitty_theme (Starship palette: $palette_name)"
    end
end
