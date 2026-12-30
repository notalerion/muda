# Muda

One Hyprland desktop, several looks. Change the whole desktop live, from a menu: bar, Start or launcher, notifications, lock screen, settings, window frames, icons and programs.

| Style | What it is |
|---|---|
| `default` | Caelestia, as its authors ship it |
| `nothing` | Black, white and dots |
| `windows` | Works and looks like Windows 11 |

You can also mix parts of them into a style of your own.

| `windows` | `nothing` |
|---|---|
| ![The windows style with Start open](pictures/windows.jpg) | ![The nothing style with its quick settings open](pictures/nothing.jpg) |

> **In development.** It runs as the daily session of one PC with two screens. On a laptop (ASUS ROG G513) it builds, passes its checks and reaches the lights, fans, power modes and charge limit, but nobody has worked in it there yet, so keep another session to log in to.

## What is in it
- Minimise, snap, Alt+Tab, Task View, a taskbar with previews, a desktop with icons and a bin.
- Settings with real pages: display, sound, network, Bluetooth, power, apps, colours, taskbar.
- Several screens, also upright ones.
- Parts that do not depend on each other: a new part is a new folder (`docs/SLOTS.md`), a new function is a module you can switch off (`docs/MODULES.md`).
- The system and its looks are two things: make a whole theme of your own (`docs/THEMES.md`), or a widget (`docs/WIDGETS.md`).
- Updates that can be taken back (`docs/LTS.md`).

## A wallpaper that follows the sun
![The same city by day, at sunset, at night and in the last light](pictures/wallpaper.jpg)

Eight loops, day, dusk, night and last light, wide and upright: [download them](https://github.com/notalerion/muda/releases/tag/wallpapers) into `~/Pictures/Wallpapers` and choose any of them, Muda shows the one of the hour. Fan art of the world of Arcane, not from its makers. The city is drawn by `modules/wallpapers/arcane-city`. Your own can do the same: name them `NAME-sun-day.mp4`, `NAME-sun-night.mp4` and so on.

## Try it
Needs Arch Linux, Hyprland 0.57 and Quickshell. `bin/muda install` only shows what it would do; `bin/muda install --yes` does it. `bin/muda doctor` says what is missing, `bin/muda uninstall` takes it away.

It keeps itself new: once a day it looks for a new version, builds and checks it in the background, and uses it after the next sign in. The one before stays (`muda rollback`). Settings > Updates switches this off.

A complete system on an ISO, with this desktop, is planned. The desktop will stay usable without it.

## Icons and names
No file of Microsoft or Nothing is in here. The icons are free ones; genuine Windows icons can be imported from your own Windows ISO (`modules/windows-icons/import`) and stay on your PC. Windows is a trademark of Microsoft, Nothing of Nothing Technology. This project belongs to neither.

## Thanks and licence
Built on [Caelestia](https://github.com/caelestia-dots/shell) (GPL-3.0) and [Quickshell](https://quickshell.org), with parts adapted from [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (GPL-3.0). Icon sources: `modules/icons/CREDITS.md`; other notices lie next to the files. Written with the help of AI agents.

GPL-3.0. See `LICENSE`.
