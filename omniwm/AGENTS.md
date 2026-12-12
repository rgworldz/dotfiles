# omniwm dotfiles — router

Stow package `omniwm/` → `~/.config/omniwm/`. Live shell config is
`shell/shell.luau` (a copy, NOT a symlink — symlinked shell dirs loop the
observer). Repo copy is a snapshot; copy over live to rebuild.

## Go to

- Widget override traps + upstream-diff commands: `shell/widgets/NOTES.md`
- Audio visualizer placements/toggle/deploy: `shell/widgets/audio-visualizer/README.md`
- Docs policy enforcer: `scripts/check-docs.py` (run before committing docs)

## Verify any shell.luau / widget change

```sh
omniwmctl query shell-widgets --format json   # loaded? problems: []?
python3 scripts/check-docs.py                  # docs budget (<=250 tracked LOC)
```

Profile edits need a switch cycle to apply (`omniwmctl shell profile <other>`
then back); widget `init.luau`/`look.luau` edits reload live.

## Traps (hard-won, do not re-derive)

- `enabled` is a reserved widget option name — use `active`.
- `omniwm.store` is scoped per widget id. Cross-widget sync uses
  `shell trigger <widget> toggle-av on|off` (absolute) from island handlers.
- Component-context `omniwm.run()` accepts host commands only
  (`media toggle`, `shell trigger …`); shell strings with redirects are
  silently rejected there. Bar-widget handlers may run shell commands.
- `omniwm.run("shell set <var> …")` and `config.set` do NOT publish
  `ctx.data.vars`; only `omniwmctl shell set <var> <val>` from zsh does.
- Host drops bar widgets whose total width overflows the bar
  (trailing strip vanishes first). Widest proven: strips 320+344 top,
  240+240 bottom-center.
- `pairs()` on host tables (`ctx.data.bar`) errors — read fields directly.
- Spectrum shapes need System Audio Recording permission for OmniWM;
  without it bars rest at inset height. `ui.shape` has no fill — colour
  comes from the parent `ui.glass`; one shape per glass (host uses only
  the first mask shape per glass).
