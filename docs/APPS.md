# Everyday Applications per Style (`modules/apps/`, `modules/windows-icons/`)

Single source of truth for per-style application names, freedesktop icon names,
desktop-entry overlays (`$XDG_DATA_HOME/muda/apps/current`), clean app layout
overlays, and the private Windows 11 icon importer.

- **Scope**: `windows` and `nothing` styles carry role maps; `default` stays as
  Caelestia and upstream applications come (zero overrides, zero generated files).
- **Brand apps**: Browsers (`firefox`, `chromium`, `brave-browser`, `vivaldi-stable`,
  `librewolf`), `discord`, `steam`, `code`, `gimp`, `blender`, etc. always keep
  their original name and icon.
- **Zero forced installs**: Every role degrades cleanly when its app is not
  installed. Optional candidates are offered at install time, never required.
- **Private icons**: The repo ships only free icons (`Win11-icon-theme` GPL-3.0,
  `Fluent UI System Icons` MIT, `Breeze` LGPL-2.0). Original Windows 11 icons
  stay local-only via `modules/windows-icons/import` into
  `~/.local/share/muda/private/windows-icons/` (never committed or bundled).

## 1. Role Map & App Evaluation

Sizes for installed packages are read from `/var/lib/pacman/local/` on this
machine; uninstalled optional candidates are marked `(optional)`.

| Role | Preferred / Candidate App | License | Maintained | Installed Size | `windows` Name & Fidelity | `nothing` Name & Fidelity | Shot |
|---|---|---|---|---|---|---|---|
| `files` | **Dolphin** (`org.kde.dolphin`, owned by `@idle-` in `docs/FILES.md`) | LGPL-2.0-or-later | Active (KDE 26.08) | 16.3 MiB | **File Explorer** (`system-file-manager`) — High (Explorer layout via `@idle-` + Fluent Kvantum) | **Files** — High (clean monochrome via Breeze/Nothing palette) | `build/shots/apps-windows.png`, `apps-nothing.png` |
| `terminal` | **kitty** (`kitty`, themed by `@screens-` in `modules/terminal/`) | GPL-3.0-only | Active (0.50.0) | 81.3 MiB | **Terminal** (`utilities-terminal`) — High (Fluent tabs, PowerShell prompt, hyprbars title bar) | **Terminal** — High (pure black/white/red prompt + theme) | `build/shots/apps-windows.png`, `apps-nothing.png` |
| `settings` | **muda Nexus** (`muda-settings`, styled by `@win-` in `docs/SETTINGS.md`) | GPL-3.0-or-later | Active (in-repo) | built-in | **Settings** (`preferences-system`) — High (Windows 11 Settings kit) | **Settings** — High (Glyph monochrome kit) | `build/shots/apps-windows.png` |
| `text-editor` | windows: **our Notepad** (`muda-notepad`, section 1b). Else **KWrite** / **Kate** (`org.kde.kwrite`, `org.kde.kate`) | GPL-2.0 / LGPL-2.0 | Active (KDE 26.08) | 36.1 MiB (shared) | **Notepad** (`accessories-text-editor`) — High (`configs/windows/kwriterc`: menu+tabs+wrap, no toolbar/minimap) | **Notes** — High (clean minimal editor) | `build/shots/apps-windows.png`, `apps-nothing.png` |
| `calculator` | windows: **our Calculator** (`muda-calculator`). Else **KCalc** (`org.kde.kcalc`) | GPL-2.0 / LGPL-2.0 | Active (KDE 26.08) | 3.0 MiB | **Calculator** (`accessories-calculator`) — Medium-High (`configs/windows/kcalcrc`: Standard mode, no menu/status bar) | **Calculator** — High (compact monochrome keypad) | `build/shots/apps-windows.png`, `apps-nothing.png` |
| `photos` | **Gwenview** (`org.kde.gwenview`) | GPL-2.0 / LGPL-2.0 | Active (KDE 26.08) | 11.5 MiB | **Photos** (`accessories-image-viewer`) — Medium-High (`configs/windows/gwenviewrc`: sidebar & status hidden) | **Gallery** — High (edge-to-edge monochrome viewer) | `build/shots/apps-windows.png` |
| `video` | **Haruna** (`org.kde.haruna`, fallback `mpv`) | GPL-3.0-or-later | Active (1.9.0) | 6.8 MiB | **Media Player** (`multimedia-video-player`) — Medium-High (Qt/Kirigami + Fluent palette) | **Video** — High (minimal player chrome) | — |
| `music` | **Elisa** (`org.kde.elisa`) or **Amberol** (`io.bassi.Amberol`) *(optional)* | LGPL-3.0 / GPL-3.0 | Active (KDE / GNOME) | ~6–9 MiB *(optional)* | **Media Player** (`multimedia-audio-player`) — Medium (Elisa matches Qt stack best; Amberol is minimal GTK4) | **Music** — High | — |
| `pdf` | **Okular** (`org.kde.okular`) | GPL-2.0 / LGPL-2.0 | Active (KDE 26.08) | 19.6 MiB | **PDF Reader** (`accessories-document-viewer`) — Medium-High (`configs/windows/okularrc`: clean top bar, left panel off) | **Documents** — High | — |
| `archives` | **Ark** (`org.kde.ark`) | GPL-2.0 / LGPL-2.0 | Active (KDE 26.08) | 5.2 MiB | **Compressed Folders** (`accessories-archiver`) — Medium (Qt/Fluent look; Dolphin also browses archives inline) | **Archives** — High | — |
| `screenshots` | **Spectacle** (`org.kde.spectacle`, plus shell `capture` slot) | GPL-2.0 / LGPL-2.0 | Active (KDE 6.8) | 6.7 MiB | **Snipping Tool** (`accessories-screenshot`) — High (shell screenshot slot + Spectacle) | **Capture** — High | — |
| `task-manager` | **plasma-systemmonitor** (installed); optional: **rproc** (`Trystan-SA/rproc`) or **Mission Center** | GPL-2.0 / MIT / GPL-3.0 | Active (KDE 6.8 / active upstream) | 3.0 MiB (installed) | **Task Manager** (`utilities-system-monitor`) — Medium with plasma-systemmonitor; **Very High** with `rproc` (Rust/Slint, MIT, native Win11 Task Manager layout, low RAM) or `Mission Center` (Rust/GTK4+Adwaita, GPL-3.0, Win11 layout, heavier Flatpak/GTK4 stack) | **Monitor** — High with plasma-systemmonitor | — |
| `mail` | **Thunderbird** (`org.mozilla.Thunderbird`) | MPL-2.0 | Active (159.0) | 304.3 MiB | **Mail** (`internet-mail`) — Medium (follows GTK theme + icon; own XUL/HTML chrome) | **Mail** — Medium | — |
| `calendar` | **Merkuro Calendar** (`org.kde.merkuro.calendar`) or **GNOME Calendar** *(optional)* | GPL-3.0 | Active | ~10–15 MiB *(optional)* | **Calendar** (`x-office-calendar`) — Medium (Qt/Kirigami matches stack) | **Calendar** — Medium | — |
| `clock` | **KClock** (`org.kde.kclock`) or **GNOME Clocks** *(optional)* | GPL-2.0 / GPL-3.0 | Active | ~3–5 MiB *(optional)* | **Clock** (`accessories-clock`) — High (Qt/Kirigami, clean alarms/timer/stopwatch) | **Clock** — High | — |
| `weather` | **KWeather** (`org.kde.kweather`) or **GNOME Weather** *(optional)* | GPL-2.0 / GPL-3.0 | Active | ~3–5 MiB *(optional)* | **Weather** (`weather-few-clouds`) — Medium-High (shell widget covers quick glance) | **Weather** — Medium | — |
| `camera` | **GNOME Snapshot** (`org.gnome.Snapshot`) or **Kamoso** *(optional)* | GPL-3.0 / GPL-2.0 | Active | ~4–8 MiB *(optional)* | **Camera** (`accessories-camera`) — High (PipeWire camera, minimal shutter UI) | **Camera** — High | — |
| `paint` | **Pinta** (`com.github.PintaProject.Pinta`, installed; alt: KolourPaint) | MIT | Active (3.1.2) | 20.0 MiB | **Paint** (`accessories-painting`) — Medium-High (GTK4 + Fluent theme, lightweight Paint/Paint.NET workflow) | **Draw** — Medium | — |
| `disks` | **KDE Partition Manager** (`org.kde.partitionmanager`) | GPL-2.0-or-later | Active (KDE 26.08) | 6.9 MiB | **Disk Management** (`partitionmanager`) — Medium-High (Qt + Fluent Kvantum) | **Disks** — High | — |
| `software` | **Pamac** (`org.manjaro.pamac.manager`, fallback Discover) | GPL-3.0-or-later | Active (11.7.4) | 0.9 MiB | **Store** (`system-software-install`) — Medium (GTK + Fluent theme; brand-free label) | **Apps** — Medium | — |
| `web-browser` | **Firefox** / Chromium / Brave / Vivaldi / LibreWolf | MPL-2.0 / BSD | Active (Firefox 160.0) | 307.2 MiB | *Preserved* — real brand name & icon never overridden | *Preserved* | `build/shots/apps-windows.png` |

### Task Manager Candidate Notes (`rproc` vs `Mission Center` vs `plasma-systemmonitor`)

- **Default (already installed)**: `plasma-systemmonitor` (3.0 MiB, GPL-2.0, Qt6/Kirigami — zero extra install, follows Qt theme cleanly).
- **Recommended optional Windows-like upgrade**: `Trystan-SA/rproc` (MIT, Rust + Slint) — directly modeled on Windows 11 Task Manager (Processes, Performance graphs for CPU/RAM/Disk/Net/GPU, Startup/Services), lightweight native binary without GTK4/Libadwaita or Flatpak overhead.
- **Alternative optional upgrade**: `Mission Center` (`gitlab.com/mission-center-devs/mission-center`, GPL-3.0-or-later, Rust + GTK4/Libadwaita) — very close Windows 11 Performance graphs, heavier runtime and Libadwaita headerbar overrides GTK theme partially.
- Both `rproc` and `io.missioncenter.MissionCenter` are already listed in `modules/apps/styles/{windows,nothing}.json` so installing either works automatically with zero config edits.

## 1b. Programs of Windows 11: twin, theme or leave (ticket 14)
The KDE programs keep their own names beside ours. Ours exist only in the `windows` style and
open their files there, unless the user chose another program (`mimeapps.list` of the user wins).

| Program | Decision | Why |
|---|---|---|
| Calculator | Our own, `modules/twins` | KCalc has another key layout, no history or converter pages. The unoplatform port brings .NET and Skia, far heavier than the program |
| Notepad | Our own | KWrite has a tool bar, sidebars and other menus that its settings cannot move |
| Photos, Media Player, Snipping Tool | Left: Gwenview, Haruna or Elisa, Spectacle and the shell | Their Windows theme is enough (decided by the coordinator) |
| Terminal | kitty, title row drawn by `modules/terminal/kitty/windows_tabs.py` | A finished, fast terminal; only the row was missing |
| Paint | Left: Pinta | A drawing program is large; Pinta has the tools and works |
| Clock | Left: KClock, optional | Alarms must ring with the window closed, which KClock does through its own service |
| Camera | Left: Snapshot, optional | Already one picture, one button and nothing else |

## 2. Architecture & Live Switching

1. **Shell identity (`services.apps.identity(appId)`)**:
   - Reads `modules/apps/styles/<style>.json` merged per role and per field with
     `~/.config/muda/modules/apps/styles/<style>.json` (and parent style via `extends`).
   - Reactive `identityRevision` updates taskbar, start menu, search, Alt+Tab,
     and notifications live on `switchTo` with zero restart.
2. **External programs (`modules/apps/apply.py`)**:
   - Generates `.desktop` files strictly inside `$XDG_DATA_HOME/muda/apps/profiles/<style>/applications/`
     behind one atomic symlink `$XDG_DATA_HOME/muda/apps/current` placed first in `XDG_DATA_DIRS`.
   - Strips conflicting localized `Name[...]=` inside `[Desktop Entry]` only
     (preserving `[Desktop Action *]`), sanitizes control characters, appends the
     original app name to `Keywords=`, and never touches `~/.local/share/applications`
     or `/usr/share/applications`.
   - Verified live in `tests/parts/apps`: Quickshell `DesktopEntries` picks up
     the initial `windows` overlay (`File Explorer`, `Terminal`, `Settings`) AND
     reflects a live `apply.py apply nothing` switch (`Files`, `Notes`) with zero
     restart. `reset` removes all generated files and the `current` symlink.
3. **Qt/GTK Look & App Layout Overlays**:
   - Qt style engine via `themes/` (`@idle-`): `kvantum` (`Fluent-roundDark` /
     `Fluent-round`) for `windows`, `Breeze` for `nothing`, Caelestia's wallpaper
     scheme for `default`. Missing Kvantum or Qt ABI mismatch falls back cleanly
     to `Breeze` then `Fusion`.
   - Clean per-style layout overlays for KWrite, Kate, KCalc, Gwenview, and
     Okular live in `modules/apps/configs/{windows,nothing}/` and are exposed
     under our own `$XDG_DATA_HOME/muda/apps/current/xdg-config/` overlay (never
     modifying `~/.config/*rc`). `default` carries no overlay so upstream apps
     and Caelestia remain untouched.
4. **Private Windows Icons (`modules/windows-icons/`)**:
   - `python3 modules/windows-icons/import <iso|wim|esd|dir>` extracts PE32/PE32+
     `RT_GROUP_ICON`/`RT_ICON` resources and UWP dark/light unplated PNGs using
     only `python3` and `7z`, building `Muda-Windows-Private-dark` and
     `Muda-Windows-Private` inheriting `Win11-dark` / `Win11` under
     `~/.local/share/muda/private/windows-icons/icons/`.
   - When present, `modules/apps/apply.py apply windows` exposes that directory
     via `$XDG_DATA_HOME/muda/apps/current/icons`. When missing or removed via
     `import remove`, free icons stay active with zero error.
