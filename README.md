<h1 align="center">Muda</h1>

<p align="center"><b>One Linux desktop that changes its whole look while you use it.</b></p>

<p align="center"><img src="pictures/muda.jpg" width="100%" alt="One desktop in three looks, side by side: windows, nothing and default"></p>

<table align="center">
<tr>
<td align="center" width="33%"><img src="pictures/download.svg" width="56" alt=""><br><b>1. Download</b><br>All parts of the image, from <a href="https://github.com/notalerion/muda/releases">Releases</a></td>
<td align="center" width="33%"><img src="pictures/stick.svg" width="56" alt=""><br><b>2. Write to the stick</b><br>8 GB or more, with <a href="https://rufus.ie">Rufus</a></td>
<td align="center" width="33%"><img src="pictures/start.svg" width="56" alt=""><br><b>3. Start</b><br>From the stick: try it, then install</td>
</tr>
</table>

<p align="center"><a href="#the-whole-system-on-a-usb-stick">Each step in detail</a> · <a href="#install-the-desktop-only">Only the desktop, on Arch Linux</a></p>

> **In development.** The system on the stick was seen in virtual machines, not yet installed on a real computer.

## Styles
The system below stays the same, only its look changes: bar, Start or launcher, notifications, lock screen, settings, window frames, icons and programs. You can also mix parts of them into a style of your own.

### `windows`
Works and looks like Windows 11, with blur if you like it.

![The windows style: Start is open, Notepad and the calculator let the desktop shine through](pictures/windows.jpg)

### `nothing`
Black, white and dots, with one red.

![The nothing style: a large clock of dots, and cards for weather, date, music and system](pictures/nothing.jpg)

### `default`
Caelestia, as its authors ship it. Its colors come from the wallpaper.

![The default style: its dashboard with weather, calendar, system and music](pictures/default.jpg)

## What is in it
| | |
|---|---|
| **Windows** | Minimise, snap, Alt+Tab, Task View, a taskbar with previews, a desktop with icons and a bin |
| **Settings** | Real pages for display, sound, network, Bluetooth, power, apps, colors and the taskbar |
| **Widgets** | Clocks, weather, music, system and more, painted or plain, placed by hand on the desktop |
| **Screens** | Several of them, also upright ones, each with its own desktops or all together |
| **Laptop** | Lights, fans, power modes and a charge limit, through a layer that others can add devices to |
| **Updates** | Built and checked in the background, and they can be taken back |

### Blur instead of gray
See the desktop through every window, choose how much, and the shape of windows with it: Settings > Personalization > Colors.

| Windows | The options |
|---|---|
| ![Notepad and the calculator with the desktop blurred behind them](pictures/blur.jpg) | ![Personalization, Colors](pictures/colors.jpg) |

## A wallpaper that follows the sun
![The same city by day, at sunset, at night and in the last light](pictures/wallpaper.jpg)

Eight loops, day, dusk, night and last light, wide and upright: [download them](https://github.com/notalerion/muda/releases/tag/wallpapers) into `~/Pictures/Wallpapers` and choose any of them, Muda shows the one of the hour. Fan art of the world of Arcane, not from its makers. The city is drawn by `modules/wallpapers/arcane-city`. Your own can do the same: name them `NAME-sun-day.mp4`, `NAME-sun-night.mp4` and so on.

## The whole system, on a USB stick
![The installer, the start menu, the first start and the sign-in](pictures/system.jpg)

For a computer without Linux, or beside Windows. It installs without internet, encrypted if you want, and asks one password.

1. Download all parts of the image from [Releases](https://github.com/notalerion/muda/releases) into one folder.
2. Put them together. Linux: `cat muda-1.iso.part* > muda-1.iso`, then `sha256sum -c muda-1.iso.sha256`. Windows, in the Command Prompt: `copy /b muda-1.iso.part0+muda-1.iso.part1+muda-1.iso.part2+muda-1.iso.part3 muda-1.iso`
3. Write `muda-1.iso` to a stick of 8 GB or more, with [Rufus](https://rufus.ie) in DD mode or [ISO Image Writer](https://apps.kde.org/isoimagewriter/).
4. Switch Secure Boot off, start from the stick, and open "Test this computer" before you install.

Copy what you want to keep to another disk first: "Whole disk" erases the disk you choose.

## Install the desktop only
Needs Arch Linux, Hyprland 0.57 and Quickshell.

```sh
git clone https://github.com/notalerion/muda
cd muda
bin/muda install         # only shows what it would do
bin/muda install --yes   # does it
```

It runs as the daily session of one PC with two screens. On a laptop (ASUS ROG G513) it builds, passes its checks and reaches the lights, fans, power modes and charge limit, but nobody has worked in it there yet, so keep another session to log in to.

The first start asks a few questions, and every answer counts at once.

![The first start, choosing a style](pictures/first-start.jpg)

| Command | What it does |
|---|---|
| `bin/muda doctor` | Says what is missing |
| `muda rollback` | Goes back to the version before |
| `bin/muda uninstall` | Takes it away |

It keeps itself new: once a day it looks for a new version, builds and checks it in the background, and uses it after the next sign in. Settings > Updates switches this off.

How versions and updates work: [`docs/LTS.md`](docs/LTS.md).

## Make it yours
| To make | Read |
|---|---|
| A whole theme | [`docs/THEMES.md`](docs/THEMES.md) |
| A widget | [`docs/WIDGETS.md`](docs/WIDGETS.md) |
| A part of a style, such as a bar | [`docs/SLOTS.md`](docs/SLOTS.md) |
| A function that can be switched off | [`docs/MODULES.md`](docs/MODULES.md) |

## Icons and names
No file of Microsoft or Nothing is in here. The icons are free ones; genuine Windows icons can be imported from your own Windows ISO (`modules/windows-icons/import`) and stay on your PC. Windows is a trademark of Microsoft, Nothing of Nothing Technology. This project belongs to neither.

## Thanks and licence
Built on [Caelestia](https://github.com/caelestia-dots/shell) (GPL-3.0) and [Quickshell](https://quickshell.org), with parts adapted from [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (GPL-3.0). Icon sources: `modules/icons/CREDITS.md`; the three signs at the top are from [Fluent UI System Icons](https://github.com/microsoft/fluentui-system-icons) (MIT); other notices lie next to the files. Written with the help of AI agents.

GPL-3.0. See `LICENSE`.

Muda is a project by [notalerion](https://github.com/notalerion).
