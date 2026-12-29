# Private Windows Assets Importer (`modules/windows-icons/`)

This repository ships only free icons, cursors, and sounds (`Fluent UI System
Icons` MIT, `Win11-icon-theme` GPL-3.0, `Qogir` / `breeze_cursors`, `freedesktop`
sound theme). Users who own a Windows 11 image can locally import their original
assets into private freedesktop themes:

- **Icons**: `icons/Muda-Windows-Private` and `icons/Muda-Windows-Private-dark`
  (inheriting free icon themes for any missing icon).
- **Pointer theme**: `icons/Muda-Windows-Private/cursors/` and
  `icons/Muda-Windows-Private-dark/cursors/` (pure-Python `.cur`/`.ani` -> Xcursor
  conversion with standard X11/Wayland/CSS cursor aliases).
- **System sounds**: `sounds/Muda-Windows-Private/stereo/*.wav` (freedesktop
  sound theme with `Inherits=freedesktop`).
- **Icon font**: `fonts/SegoeIcons.ttf`, for the glyphs of the shell and of our own programs.
- **Settings pictures**: `settings/nav/NAME-{40,80}.png` and
  `settings/devices/NAME-96.png`, taken out of the Settings app's `.pri` file by
  content hash. A Windows build with other pictures leaves the free ones in place.

Private assets **never** enter this repository, releases, commits, or public
screenshots. `mapping.json` stores resource names and integer IDs only — no
images, cursors, or audio.

## Requirements

- `python3` (standard library only; Pillow optional for rare compressed DIBs)
- `7z` (only needed when importing from `.iso`, `.wim`, or `.esd` images)

## Usage

```sh
# Import from a mounted Windows partition, install.wim/esd, or Windows ISO
python3 modules/windows-icons/import /path/to/windows.iso
python3 modules/windows-icons/import /path/to/install.wim --index 1
python3 modules/windows-icons/import /mnt/windows

# Windows Terminal is not in every Windows image. Put its terminal.ico (from an installed
# Terminal, or res/terminal.ico of microsoft/terminal, CC BY-ND: private use only) beside the
# Windows folder of the source, then import as above
cp terminal.ico /mnt/windows/

# Inspect status (missing or broken falls back to free themes with no error)
python3 modules/windows-icons/import status

# Remove ONLY the private destination folder (icons, cursors, and sounds)
python3 modules/windows-icons/import remove
```

Default destination: `~/.local/share/muda/private/windows-icons/` (override with
`--dest DIR`). The tool refuses to write inside this repository or any git
repository, and refuses to remove any directory lacking its
`.muda-windows-icons-private` marker.

When present and exposed through `XDG_DATA_DIRS`, `themes/` prefers the private
icon, cursor, and sound themes ahead of the free ones; if missing or removed,
the free shipped themes are used cleanly without error.
