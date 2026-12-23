# ==============================================================================
# 1. Environment & Paths (Universal)
# ==============================================================================

# User paths (fish_add_path safely ignores non-existent directories)
fish_add_path ~/.cargo/bin ~/.local/bin

# Global environment variables
set -gx STARSHIP_CONFIG ~/.config/starship/starship.toml
set -gx EZA_CONFIG_DIR ~/.config/eza
set -gx AGY_CLI_HIDE_ACCOUNT_INFO 1

# OS-specific paths and platform tools
switch (uname)
    case Darwin
        # macOS Homebrew
        fish_add_path /opt/homebrew/bin
        if test -x /opt/homebrew/bin/brew
            eval (/opt/homebrew/bin/brew shellenv)
            # Speed & privacy tuning
            set -gx HOMEBREW_NO_AUTO_UPDATE 1     # skip slow auto-update before every install
            set -gx HOMEBREW_NO_ANALYTICS 1       # no analytics ping
            set -gx HOMEBREW_NO_ENV_HINTS 1       # hide env-var hints
            set -gx HOMEBREW_INSTALL_CLEANUP 1    # auto-clean old versions after upgrades
        end
    case Linux
        # Linuxbrew (supports KDE SuiPlay0x1)
        if test -x /home/linuxbrew/.linuxbrew/bin/brew
            eval (/home/linuxbrew/.linuxbrew/bin/brew shellenv)
        end

        # Linux clipboard compatibility wrappers for macOS pbcopy / pbpaste
        if not command -q pbcopy
            function pbcopy --description "Copy stdin to clipboard on Linux"
                if set -q WAYLAND_DISPLAY; and command -q wl-copy
                    wl-copy $argv
                else if command -q xclip
                    xclip -selection clipboard $argv
                else if command -q xsel
                    xsel --clipboard --input $argv
                end
            end
        end

        if not command -q pbpaste
            function pbpaste --description "Paste clipboard to stdout on Linux"
                if set -q WAYLAND_DISPLAY; and command -q wl-paste
                    wl-paste $argv
                else if command -q xclip
                    xclip -selection clipboard -o $argv
                else if command -q xsel
                    xsel --clipboard --output $argv
                end
            end
        end
end

# ==============================================================================
# 2. Interactive Session Configuration
# ==============================================================================
if status is-interactive

    # --- Prompt & Keybindings ---
    set -g fish_greeting
    set -g fish_key_bindings fish_vi_key_bindings

    if command -q starship
        starship init fish | source
    end

    if command -q zoxide
        zoxide init fish | source
    end

    # fzf (key bindings via PatrickF1/fzf.fish plugin)
    if command -q fzf
        fzf --fish | source
        # Customise fzf.fish bindings (Ctrl+Alt+F=files, Ctrl+R=history,
        # Ctrl+Alt+L=git log, Ctrl+Alt+S=git status, Ctrl+Alt+P=processes)
        fzf_configure_bindings --directory=\cf --history=\cr --git_log=\cl --git_status=\cs --processes=\cp
    end

    # --- Aliases & Abbreviations ---

    # eza (modern ls)
    if command -q eza
        alias ls 'eza -lh --group-directories-first --icons=auto'
        alias lsa 'ls -a'
        alias lt 'eza --tree --level=2 --long --icons --git'
        alias lta 'lt -a'
    end

    # Git abbreviations
    abbr -a gd "git diff"
    abbr -a gds "git diff --staged"
    abbr -a gdw "git diff --word-diff" # Inline word changes (great for long TOML/JSON lines)
    abbr -a dgd "git -C ~/dotfiles diff" # Quick dotfiles diff

    # --- Functions & Utilities ---

    # Quick tool wrappers (passing $argv enables arguments like target directory for yazi)
    function fetch --description "Run fastfetch"
        python3 ~/.config/fastfetch/sync-scene-theme.py
        fastfetch $argv
    end

    function yz --description "Run yazi file manager"
        yazi $argv
    end

    # Dotfiles management & reload
    function reload --description "Reload fish configuration"
        source ~/.config/fish/config.fish
        and echo "config reloaded"
    end

    function dotsync --description "Sync dotfiles with GitHub"
        set -l prev_dir (pwd)
        cd ~/dotfiles
        if test -n "$(git status --porcelain)"
            git add .
            git commit -m "Sync from "(hostname)
        end
        git pull --rebase
        and git push
        cd $prev_dir
        source ~/.config/fish/config.fish
        echo "Dotfiles synced and reloaded!"
    end

    # Configuration shortcuts (*cfg)
    function fcfg --description "Edit fish config"
        nvim ~/.config/fish/config.fish
    end

    function ffcfg --description "Edit fastfetch config"
        nvim ~/.config/fastfetch/config.jsonc
    end

    function bcfg --description "Edit btop config"
        nvim ~/.config/btop/btop.conf
    end

    function kcfg --description "Edit kitty config"
        nvim ~/.config/kitty/kitty.conf
    end

    function scfg --description "Edit starship config"
        nvim ~/.config/starship/starship.toml
    end

    function acfg --description "Edit aerospace config"
        nvim ~/.config/aerospace/aerospace.toml
    end

    function yzcfg --description "Edit yazi config"
        nvim ~/.config/yazi/yazi.toml
    end

    function omcfg --description "Edit omniwm config"
        nvim ~/.config/omniwm/settings.toml
    end

    # Homebrew shortcuts
    if command -q brew
        function bi --description "brew install" --wraps "brew install"
            brew install $argv
        end

        function bs --description "brew search" --wraps "brew search"
            brew search $argv
        end

        function bu --description "brew update + upgrade" --wraps "brew upgrade"
            brew update
            brew upgrade $argv
        end

        function br --description "brew uninstall" --wraps "brew uninstall"
            brew uninstall $argv
        end

        function bl --description "brew list" --wraps "brew list"
            brew list $argv
        end

        function bc --description "brew cleanup" --wraps "brew cleanup"
            brew cleanup $argv
        end
    end

    # macOS Mole shortcuts
    if test (uname) = Darwin; and command -q mo
        function mostats --description "mo status" --wraps "mo status"
            mo status $argv
        end

        function moclean --description "mo clean" --wraps "mo clean"
            mo clean $argv
        end

        function mouni --description "mo uninstall" --wraps "mo uninstall"
            mo uninstall $argv
        end
    end

end

# >>> grok installer >>>
fish_add_path $HOME/.grok/bin
# <<< grok installer <<<

# fish_add_path returns 1 when every directory is already on PATH.
# That status is what `reload` would otherwise leave for the prompt.
true
