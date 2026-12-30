# Apps Module (`modules/apps/`)

Per-style names, icons, generated XDG desktop entries, and clean KDE/Qt app
config overlays for everyday desktop roles (`files`, `terminal`, `settings`,
`text-editor`, `calculator`, `photos`, `video`, `music`, `pdf`, `archives`,
`screenshots`, `task-manager`, `services`, `mail`, `calendar`, `clock`, `weather`, `camera`,
`paint`, `disks`, `store`, `software`, `web-browser`).

Brand applications (browsers, Discord, Steam, VS Code, GIMP, Blender) keep their
own names and icons.

## Files

- `styles/{windows,nothing,default}.json` — Format-1 role maps read directly by
  `services.apps.identity(appId)` (taskbar, start menu, Alt+Tab, notifications,
  title bar) and by `apply.py`.
- `apply.py` — Generates style-specific `.desktop` entries strictly inside
  `$XDG_DATA_HOME/muda/apps/profiles/<style>/applications/` behind one atomic
  symlink `$XDG_DATA_HOME/muda/apps/current` (placed first in `XDG_DATA_DIRS`).
  Never edits `~/.local/share/applications`, `/usr/share/applications`, or user
  `~/.config/*rc` files. `reset` removes everything cleanly.
- `configs/{windows,nothing}/` — Per-style minimal layout overlays (`kwriterc`,
  `katerc`, `kcalcrc`, `gwenviewrc`, `okularrc`) exposed under our own data dir,
  never overwriting user config files (`default` has no overlay).
- `configs/{windows,nothing}-{dark,light}/` — groups added to those files for the
  colour mode: KCalc key colours, name of the editor theme.
- `editor/*.theme` — editor colours of KWrite and Kate per style and mode, made from
  Breeze of KSyntaxHighlighting (MIT, Volker Krause and Dominik Haumann).
- `kxmlgui/kwrite/kateui.rc` — KWrite 26.08's own layout (LGPL-2.0-or-later) with one row
  of icons. It has KWrite's version number, so a newer KWrite uses its own again. Do not
  mark a toolbar `deleted` (KWrite crashes) or `hidden` (KWrite stores it, and it stays
  hidden in `default`).
- KCalc starts with `-style breeze`: Kvantum draws its own frame over the key colours.
- `module.json` — `docs/MODULES.md` manifest for generated Settings controls.

## Which program does a job

`shell/assets/programs.json` is the list: job, programs in order, package names, file types. The
first installed one is used until the user picks another in Settings > Apps > Default apps. The
choice, and what was there before, is in `~/.config/muda/modules/apps/choice.json` (written by
`shell/modules/nexus/apps.py role`); it gets the name and icon of the job here too.
Konsole takes its colours from the kitty theme of the style, through this overlay.

## User Overrides

Users can override any role's `name`, `icon`, `desktopIds`, or `wmClasses`
per style in `~/.config/muda/modules/apps/styles/<style>.json` (merged per role
and per field over the shipped map), or through the generated Settings page.

## Usage

```sh
python3 modules/apps/apply.py apply windows
python3 modules/apps/apply.py resolve org.kde.dolphin --style windows
python3 modules/apps/apply.py list --style windows
python3 modules/apps/apply.py env
python3 modules/apps/apply.py reset
```
