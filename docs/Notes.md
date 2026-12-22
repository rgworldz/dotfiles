# Omarchy install notes

Fresh **Omarchy** (Arch Linux + Hyprland) setup for this dotfiles repo.

Omarchy already provides the window manager, tiling, borders, bar, and launcher
(Hyprland + Waybar). So the macOS-only packages here are **not** used:

| Package | Stow on Omarchy? | Why |
|---|---|---|
| `fish` | ✅ yes | shell config |
| `kitty` | ✅ yes | terminal |
| `btop` | ✅ yes | system monitor |
| `fastfetch` | ✅ yes | fetch |
| `starship` | ✅ yes | prompt |
| `aerospace` | ❌ no | macOS tiling WM — Hyprland replaces it |
| `borders` | ❌ no | macOS borders — Hyprland draws its own |
| `sketchybar` | ❌ no | macOS bar — Waybar replaces it |

`aerospace`, `borders`, and `sketchybar` each contain a `.stow-local-ignore`
that ignores the whole package, so stowing them by mistake is a no-op.
Delete that file only if you want to stow them on macOS.

---

## 1. Clone

```bash
git clone https://github.com/rgworldz/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

## 2. Install dependencies (Arch)

```bash
sudo pacman -S --needed \
  stow fish kitty btop fastfetch starship \
  fzf zoxide eza yazi neovim jq wl-clipboard \
  ttf-jetbrains-mono-nerd
```

Notes:

- `ttf-jetbrains-mono-nerd` provides the `JetBrainsMono Nerd Font` kitty uses.
  Add `ttf-nerd-fonts-symbols` if icons render as boxes.
- Arch is rolling, so `fzf` is new enough for `fzf --fish` (needs ≥ 0.48).
- No `yay`/`paru` needed for the packages above.
- `starship` is in `extra`; if your mirror is stale, `sudo pacman -Syu` first.

## 3. Back up Omarchy's configs (only if stow reports conflicts)

Stow will not overwrite existing real files. Omarchy may already ship
`~/.config/fish`, `~/.config/btop`, etc. If `stow` complains, move them aside:

```bash
mkdir -p ~/.config-backup
for d in fish kitty btop fastfetch starship; do
  [ -e ~/.config/$d ] && [ ! -L ~/.config/$d ] && mv ~/.config/$d ~/.config-backup/
done
```

## 4. Stow the Linux packages

```bash
cd ~/dotfiles
stow fish kitty btop fastfetch starship
```

Do **not** run `stow .` — stow the packages by name so the per-package ignores
apply. To undo later:

```bash
stow -D fish kitty btop fastfetch starship
```

`fastfetch`'s kitty logo GIF (`mahsuri_dragon.gif`) is tracked in this repo under
`fastfetch/.config/fastfetch/` and symlinked to `~/.config/fastfetch/` by the stow
above — no separate copy needed on a new machine. It only renders in a
kitty-graphics terminal (Rex/ghostty, kitty, wezterm); elsewhere fastfetch
falls back to the ASCII logo.

## 5. Install fish plugins

`fisher` itself is vendored in this repo, so this works right after stowing:

```bash
fish -c 'fisher update'
```

This installs `rose-pine/fish` and `patrickf1/fzf.fish`.

## 6. Open a new shell / terminal

```bash
exec fish
kitty
```

---

## Known issues to fix after the first stow

These are current limitations of the repo, not Omarchy problems.

### `fish_variables` carries macOS paths and an old secret

`fish/.config/fish/fish_variables` is tracked and contains macOS
`fish_user_paths` plus a stale `GEMINI_API_KEY`. Don't deploy it:

```bash
rm -f ~/.config/fish/fish_variables   # remove the stowed symlink
# and in the repo:
git rm --cached fish/.config/fish/fish_variables
```

Fish recreates a clean `fish_variables` on next start. Rotate that key if it was
ever real.

### `set_theme` palette switch fails on Linux

`fish/.config/fish/functions/set_theme.fish` uses BSD `sed -i ''`. On GNU sed
change that line to `sed -i -E ...`, or switch kitty themes directly:

```bash
kitten themes --reload-in=all Nord
```

### kitty starts with default colors

`kitty.conf` includes `current-theme.conf`, which isn't in the repo. Run once:

```bash
kitten themes --reload-in=all Nord
```

That writes `current-theme.conf` next to `kitty.conf`. Until then kitty logs a
warning and uses built-in colors.

### kitty remote-control socket

`listen_on unix:${TMPDIR}/...` needs `TMPDIR` set. If it isn't, export it in
your shell or change the line to a fixed path:

```conf
listen_on unix:/tmp/kitty-{kitty_pid}.sock
```

### btop theme

`btop.conf` sets `color_theme = "scene"`, but that theme file isn't in the repo.
btop falls back to the default theme. Either add `scene.theme` to
`~/.config/btop/themes/` or set `color_theme = "Default"`.

### kitty blur

`background_blur 70` depends on compositor support. Hyprland handles window
blur with its own rules; if kitty's blur is ignored, that's expected.

---

## What this gives you on Omarchy

- fish + starship prompt + zoxide + fzf + eza aliases
- kitty with Nord/Aetheria theme, tabs, and Alt-based shortcuts
- btop and fastfetch configs
- Hyprland/Waybar left untouched (no aerospace/borders/sketchybar)
