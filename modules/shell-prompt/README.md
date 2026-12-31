# Shell & Prompt Module (`zsh`)

Fast, modular interactive `zsh` configuration with a prompt for each style (`default`, `nothing`, `windows`).

## Installation (never replaces `~/.zshrc`)

Managed via `module.json` (`provides`: `shell-prompt`; `needs`: `zsh`, `python3`; `userFiles`: `~/.zshrc`). Enabling the module requires explicit consent, backs up any existing `~/.zshrc` under `$XDG_STATE_HOME/muda/backups/`, copies self-contained files into `${XDG_CONFIG_HOME:-~/.config}/muda/zsh/` (zero release paths), and appends one guarded block to `~/.zshrc`:

```zsh
if [ -r "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh" ]; then source "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh"; fi
```

Disabling (`undo.sh`) removes only the managed block and muda-generated files while preserving pre-existing `~/.zshrc` lines and `${XDG_CONFIG_HOME:-~/.config}/muda/zsh/user.zsh`. Personal overrides live in `${XDG_CONFIG_HOME:-~/.config}/muda/zsh/user.zsh` and load last.

## Features

- **History**: Shared across sessions, deduplicated, skips lines starting with a space, stored in `${XDG_STATE_HOME:-~/.local/state}/zsh/history`.
- **Completion**: Menu selection, case-insensitive matching, cached `zcompdump` rebuilt once every 24 hours.
- **Keys**: `Ctrl+Left/Right` (word), `Home`/`End`, `Delete`, `Ctrl+Backspace` (`^H` and kitty CSI u), `Up`/`Down` history search.
- **Optional tools** (each skipped cleanly if not installed): `zsh-autosuggestions`, `zsh-history-substring-search`, `zsh-syntax-highlighting`, `fzf`, `zoxide` (cached init), `eza` (`ll`, `la`, `lt`), `bat` (`batp`). Standard commands (`ls`, `cat`, etc.) are never replaced.
- **Prompts**: change with the style (`MUDA_PROFILE` or `${XDG_CONFIG_HOME:-~/.config}/muda/active-profile`). [Powerlevel10k](https://github.com/romkatv/powerlevel10k) draws two of them when it is installed; without it, with the switch off or without UTF-8 there is a small native one:
  - `default`: your own `~/.p10k.zsh` when there is one, else its `rainbow` look. Native: folder, branch, duration, exit code.
  - `windows`: one line, the folder as `C:\Users\<name>\...`, git, and exit code, duration and time on the right. Only drawn: real `$PWD`, copy/paste and completion stay Linux paths.
  - `nothing`: monochrome dot-accent prompt, always native.
- **Auto-fetch**: runs `fastfetch` once in the first shell of a terminal window (`SHLVL <= 1`; the kitty configuration and `shell/utils/AppRun.qml` take away the `SHLVL` of the desktop's own shells). Not in splits or new tabs (`MUDA_NO_AUTO_FETCH`/`MUDA_KITTY_SPLIT`), `tmux`, `screen`, `ssh` or scripts; switch: `"runOnOpen": false` in `${XDG_CONFIG_HOME:-~/.config}/muda/fetch/settings.json`.
- **Startup latency** (20 runs in a PTY via `tools/nested/session bash -c 'bash modules/shell-prompt/test.sh'`):
  - Without fetch (tabs, splits, or `runOnOpen: false`): median ~95 ms (< 100 ms budget).
  - With fetch (first shell of a window, cached fetch config): median ~113 ms (~+18 ms for `fastfetch`).
- **Security**: Never reads or prints environment secrets. `PROMPT_SUBST` is kept off and all untrusted strings (git branch, folder path) are passed through `psvar` (`%1v`/`%2v`), so repository or directory names can never execute commands even if `user.zsh` enables `PROMPT_SUBST`. Non-UTF-8 locales (such as `LANG=C`) fall back cleanly to ASCII glyphs.
