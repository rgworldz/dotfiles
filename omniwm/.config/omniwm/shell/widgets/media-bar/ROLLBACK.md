# Media tracker rollback

Custom `media-bar` / `now-playing` widgets.

## What is installed

- **Widget data**: `media-bar/init.luau` and `now-playing/component.luau` read
  `ctx.data.vars.media_state` instead of `ctx.data.media`.
- **Tracker**: `media-bar/poll.py` compiles `np_helper.m` into
  `libnp-helper.dylib` and runs it inside `/usr/bin/perl` via `np_worker.pl`
  (DynaLoader). MediaRemote only serves now-playing info to platform-signed
  processes.
- **Autostart**: `~/Library/LaunchAgents/com.rg8.omniwm-media-poller.plist`
  (not in git) runs `poll.py --loop`.
- **Runtime state**: `~/.local/state/omniwm/media/` (poller, helper, logs,
  dylib); artwork cache: `~/.config/omniwm/shell/media-artwork/`.
- **Shell var**: `media_state`.

## Git snapshots (repo: `~/dotfiles`)

- `7d7c4d6` / tag `omniwm-media-pre-perl-fix`: poller-backed widgets with the
  standalone helper (read MediaRemote with `entitlements=0`, returned nothing).
- `7d7c4d6^` (`0057b71`): original custom widgets (`ctx.data.media`, no
  tracker, no LaunchAgent) — the true "undo everything" baseline.

Perl + dylib helper changes after `7d7c4d6` are uncommitted unless committed.

## A. Roll back only the perl + dylib helper fix

Keeps the poller-backed widgets. Note: this restores the standalone helper
that MediaRemote rejects (`entitlements=0`), so the widget shows nothing while
media plays.

```sh
cd ~/dotfiles
git checkout omniwm-media-pre-perl-fix -- \
  omniwm/.config/omniwm/shell/widgets/media-bar/np_helper.m \
  omniwm/.config/omniwm/shell/widgets/media-bar/poll.py
rm -f omniwm/.config/omniwm/shell/widgets/media-bar/np_worker.pl
src=~/dotfiles/omniwm/.config/omniwm/shell
rsync -a "$src/widgets/media-bar/np_helper.m" \
         "$src/widgets/media-bar/poll.py" \
         ~/.config/omniwm/shell/widgets/media-bar/
rm -f ~/.config/omniwm/shell/widgets/media-bar/np_worker.pl
launchctl bootout gui/$(id -u)/com.rg8.omniwm-media-poller 2>/dev/null
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.rg8.omniwm-media-poller.plist
```

## B. Roll back everything to the original custom widget

Pre-tracker baseline. Expected result: the widget reads `ctx.data.media` again,
so a YouTube live with `duration=inf` in Helium will abort OmniWM's Now
Playing adapter (`EXC_CRASH` in the JSON writer) and media goes dark until
OmniWM restarts.

1. Restore widget Luau files in the repo:

   ```sh
   cd ~/dotfiles
   git checkout 7d7c4d6^ -- \
     omniwm/.config/omniwm/shell/widgets/media-bar/init.luau \
     omniwm/.config/omniwm/shell/widgets/now-playing/component.luau
   ```

2. Delete tracker files from repo and live:

   ```sh
   rm -f omniwm/.config/omniwm/shell/widgets/media-bar/{np_helper.m,poll.py,np_worker.pl}
   rm -f ~/.config/omniwm/shell/widgets/media-bar/{np_helper.m,poll.py,np_worker.pl}
   rm -f omniwm/.config/omniwm/shell/widgets/media-bar/ROLLBACK.md \
         ~/.config/omniwm/shell/widgets/media-bar/ROLLBACK.md
   ```

3. Stop and remove the LaunchAgent:

   ```sh
   launchctl bootout gui/$(id -u)/com.rg8.omniwm-media-poller 2>/dev/null
   rm -f ~/Library/LaunchAgents/com.rg8.omniwm-media-poller.plist
   ```

4. Clear the shell var and tracker state/artwork:

   ```sh
   omniwmctl shell unset media_state
   rm -rf ~/.local/state/omniwm/media ~/.config/omniwm/shell/media-artwork
   ```

5. Copy restored widget files to live:

   ```sh
   src=~/dotfiles/omniwm/.config/omniwm/shell
   rsync -a "$src/widgets/media-bar/init.luau" ~/.config/omniwm/shell/widgets/media-bar/
   rsync -a "$src/widgets/now-playing/component.luau" ~/.config/omniwm/shell/widgets/now-playing/
   ```

6. Verify (read-only):

   ```sh
   omniwmctl query shell-widgets --format json   # media-bar loaded, problems []
   ```

## C. Quick disable without reverting files

```sh
omniwmctl shell unset media_state          # widget collapses to zero width
launchctl bootout gui/$(id -u)/com.rg8.omniwm-media-poller  # stop updates
# Re-enable:
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.rg8.omniwm-media-poller.plist
```
