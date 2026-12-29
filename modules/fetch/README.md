# Fetch Module (`fastfetch`)

Profile-aware `fastfetch` configurations for `default`, `nothing`, and `windows`.

## Important note

This module changes **only** what `fastfetch` prints when invoked interactively (via the small `fastfetch` zsh function in `modules/shell-prompt/zsh/init.zsh`). `/etc/os-release`, `uname`, and all system programs continue to see the real system; those files are never modified. The unmodified binary stays available as `command fastfetch`.

## Privacy and style defaults

In **every** style (`default`, `nothing`, `windows`):
- Distribution name, distribution logo, kernel suffix, and package manager are never shown.
- Host name and user name are hidden unless explicitly enabled in settings (`showUserHost: true`).

Styles (selected from `$MUDA_PROFILE` or `${XDG_CONFIG_HOME:-~/.config}/muda/active-profile`):
- `windows`: uses the owner's gradient logo (`modules/fetch/windows-logo.txt`, `#AAEBFF` to `#005FFF`), padding top 1 / left 2, separator ` ➜ `, blue keys, neutral title (`Windows 11`), static `OS`, `Kernel` (build number), `Shell`, `Terminal`, `DE`, `WM`, real `Uptime`, `Resolution`, `CPU`, `GPU`, `Memory`, `Disk`, and colour blocks.
- `nothing`: original dot-matrix mark (`logos/nothing.txt`) with minimal rows.
- `default`: original Muda mark (`logos/muda.txt`) with real hardware rows.

## Module lifecycle (`module.json`)

- `provides`: `fetch` (`needs`: `fastfetch`, `python3`; `userFiles`: none — writes only under `~/.config/muda/fetch/` and `$XDG_CACHE_HOME/muda/fetch/`).
- `apply.sh` copies `run.sh`, configs, and logos into `~/.config/muda/fetch/` (zero release paths) and renders `settings.json` from the module's typed settings.
- `undo.sh` removes all managed files and the fetch cache cleanly.

## Settings (`${XDG_CONFIG_HOME:-~/.config}/muda/fetch/settings.json`)

Every row can be toggled or edited, a custom logo file can be set, user/host can be opted in, and auto-run on terminal open can be disabled (`runOnOpen: false`):

```json
{
  "runOnOpen": true,
  "showUserHost": false,
  "customLogo": "",
  "lines": {
    "os": { "enabled": true, "key": "OS", "text": "Windows 11 Pro" },
    "kernel": { "enabled": true, "key": "Kernel", "text": "10.0.26100.3476" },
    "gpu": { "enabled": false }
  }
}
```
