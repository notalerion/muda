# Terminal Module (`kitty`)

Kitty configuration tuned for `muda`: JetBrainsMono Nerd Font 12, translucent background, 10 px padding, slanted powerline tabs, beam cursor with trail, 20000-line scrollback, `splits,stack` layouts, `zsh`, and per-profile colours (`default`, `nothing`, `windows`, `windows-light`).

## Shortcut conflict analysis

| Action | Binding | What it takes from programs inside | Decision |
|---|---|---|---|
| Copy / Interrupt | `Ctrl+C` | None when nothing is selected (sends SIGINT `\x03`) | Kept `Ctrl+C` (`copy_and_clear_or_interrupt`); `Ctrl+Shift+C` also works |
| Paste | `Ctrl+V` | `quoted-insert` in zsh/readline; visual-block in vim/neovim (`Ctrl+Q` works in vim) | Kept `Ctrl+V` per spec; `Ctrl+Shift+V` also works |
| New tab | `Ctrl+Shift+T` | `Ctrl+T` is `fzf`'s file widget and zsh's `transpose-chars` | Switched to Windows Terminal `Ctrl+Shift+T` so `fzf` keeps `Ctrl+T`; sets `MUDA_NO_AUTO_FETCH=1` so fetch runs only on the first shell of a window |
| Close pane | `Ctrl+Shift+W` | `Ctrl+W` is zsh/readline `backward-kill-word` and vim's window prefix | Switched to Windows Terminal `Ctrl+Shift+W` (`close_window_with_confirmation ignore-shell`) so zsh and vim keep `Ctrl+W` |
| Cycle tabs | `Ctrl+Tab` / `Ctrl+Shift+Tab` | Unused by zsh, vim, tmux | Kept |
| Jump to tab | `Alt+1..9` | Numeric prefix args in zsh/readline and tmux `Alt+1..5` preset layouts | Kept; tmux users can override in `user.conf` |
| Split auto | `Alt+Shift+D` | Unused by zsh, fzf, vim, tmux | Added (matches Windows Terminal auto-split; sets `MUDA_NO_AUTO_FETCH=1` to skip auto-fetch) |
| Split right / down | `Alt+Shift+Plus` / `Alt+Shift+Minus` | Unused by zsh, fzf, vim, tmux | Kept (matches Windows Terminal; sets `MUDA_NO_AUTO_FETCH=1` to skip auto-fetch) |
| Move pane | `Alt+Arrows` | Word motion in apps that bind `Alt+Left/Right` | Kept (matches Windows Terminal); `modules/shell-prompt` binds `Ctrl+Left/Right` for word motion in zsh |
| Resize pane | `Alt+Shift+Arrows` | Unused in zsh/fzf; rare in editors | Kept (matches Windows Terminal) |
| Zoom pane | `Alt+Z` | Unused in zsh/fzf/vim; tmux uses `prefix+z` | Kept |
| Font size | `Ctrl+Plus` / `Ctrl+Minus` / `Ctrl+0` | Unused by zsh/fzf/vim/tmux | Kept |
| Search scrollback | `Ctrl+Shift+F` | Unused by zsh/fzf/vim/tmux | Kept |
| New window | `Ctrl+Shift+N` | Unused by zsh/fzf/vim/tmux | Kept |
| Shortcut help | `F1` | Help key in some TUI apps (e.g. `htop`) | Kept per spec; can be unmapped in `user.conf` |

`clear_all_shortcuts yes` disables kitty's built-in defaults (such as `Ctrl+Shift+Enter`) so only the curated list above is active.

## Remote control & live reload

Disabled by default (`allow_remote_control no`). Live theme and setting reloads work out of the box via session-scoped `SIGUSR1` whenever `liveReload` is enabled, so open kitty windows update immediately on style or light/dark switches without opening any IPC socket.

If another module needs live kitty IPC, enable the `remoteControl` module setting (or copy `kitty/remote-control.conf.example` into `${XDG_CONFIG_HOME:-~/.config}/muda/terminal/remote-control.conf`). It restricts remote control to `socket-only` under `$XDG_RUNTIME_DIR/muda-kitty` and never creates sockets in `/tmp`.

## Module lifecycle (`module.json`)

- `provides`: `terminal` (`needs`: `kitty`, `python3`; `userFiles`: `~/.config/kitty/kitty.conf`).
- `apply.sh` requires explicit consent, backs up any pre-existing `~/.config/kitty/kitty.conf` under `$XDG_STATE_HOME/muda/backups/`, copies self-contained configs and themes into `~/.config/muda/terminal/` (zero release paths), adds one managed include block, and live-reloads open kitty windows in the current session.
- `undo.sh` removes only the managed block and muda-generated files while preserving pre-existing `~/.config/kitty/kitty.conf` lines and `~/.config/muda/terminal/user.conf`.

## User overrides & optional pixel font

User rules live in `${XDG_CONFIG_HOME:-~/.config}/muda/terminal/user.conf` and load last via `include` (never overwritten by updates).

`Mineglyph Faithful` is not shipped because its licence has not been verified for redistribution; if installed locally, it can be selected via the `fontFamily` setting or `user.conf` (`font_family Mineglyph Faithful`).

## A long command has ended
`kitty/command_end.py` is a watcher: a command of 30 seconds or more in a window without the keyboard gives one notice, a press
shows its window and tab. It needs kitty's shell integration (zsh, bash and fish as the shell of the window; on by itself).
`settings.conf` carries `notify_on_cmd_finish unfocused 30 command true muda-command-end`; any line of the user for that option,
in `kitty.conf` or `user.conf`, takes its place and kitty then tells it in its own way (`never` for silence).
Quiet: editors, pagers, ssh, and what has an entry in the menu. A command typed with a space before it is not named. Values set before a program (`TOKEN=abc ./deploy`) are left out.
foot, Alacritty and WezTerm have no such option.

## Title row of Windows Terminal (windows only)
`kitty/windows_tabs.py` is loaded as a watcher and draws tabs, +, the arrow and the window buttons
in kitty's own tab bar; `kitty/windows_menu.qml` is the menu behind the arrow. It wakes only with
`tab_bar_style custom`. The window then asks Hyprland to leave its title bar out. When a step
fails, kitty's own bar and the title bar of the desktop are back (`docs/LTS.md`).
- Tabs are called "PowerShell" while a shell waits, else what the program says.
- kitty reports only clicks on that row, so nothing lights up under a resting pointer.
- Dragging the empty part needs our `hyprbars` (`start_move`); without it use `Super` + drag.
- With settings untouched the style takes Cascadia Mono (OFL-1.1) if installed, opaque, 8 px.
