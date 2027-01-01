# Icon Module Credits and Licences

`modules/icons/` combines and transforms icons from the following free-software upstream repositories. Every upstream notice is preserved here. No packs without an explicit free licence, and no Nothing Technology Limited fonts, logos, or artwork, are used.

## 1. monotile
- **Upstream**: https://github.com/TheKimi7/monotile
- **Pinned commit**: `9d45541fa8e207a18207ccdab1b06594183eb7cb`
- **Licence**: GNU General Public License v3.0 or later (`GPL-3.0-or-later`)
- **Used for**: Base app, folder (`folder-black-*`), mimetype, device, emblem, and fallback symbolic SVGs (`base/Monotile-Base*`), and plate-separation / stencil extraction algorithm adapted from `monotile/poster.py`.
- **Upstream built-in icons notice (`base/PAPIRUS-COPYRIGHT`)**:
  - **Papirus Icon Theme** (version `20250501`): https://github.com/PapirusDevelopmentTeam/papirus-icon-theme
  - Copyright 2016–2017 Alexey Varfolomeev, Sergei Eremenko, Papirus Development Team — `GPL-3.0`.
  - Original sources credited by Papirus:
    - Paper Icon Theme (Sam Hewitt) — `LGPL-3.0`
    - Numix Icon Theme & Numix Core (Numix Project) — `GPL-3.0`
    - elementary+ Icon Theme (elementaryPlus contributors) — `GPL-3.0`

## 2. dotware
- **Upstream**: https://github.com/BocchiTheRockEnjoyer/dotware
- **Pinned commit**: `efbf1aca624bc9823f843bb853029f6be2e3ea03`
- **Licence**: GNU General Public License v3.0 (`GPL-3.0`)
- **Used for**: Dot-matrix action, tray, status, settings, and weather icon glyphs (`icons/nothing-dots/`), sanitized and recoloured to strictly follow `docs/ICONS.md` (`#D71921` urgent-only accent, neutral monochrome elsewhere).

## 3. Arcticons-Linux
- **Upstream**: https://github.com/Arcticons-Team/Arcticons-Linux (moved to https://codeberg.org/Arcticons/Arcticons-Linux)
- **Pinned commit**: `d7df545293b73e7a1b8a5ef7d4ff5fb4bafc7543`
- **Licence**: GNU General Public License v3.0 (`GPL-3.0`)
- **Used for**: Outlined monochrome Linux desktop app and system shapes (`arcticons-dark/scalable/`, `mapping.yaml`), normalized onto the `Muda-Nothing` circle tile and uniform stroke weight.

- `prototype/profiles/styles/nothing/glyph/signs.json` holds signs of sections 3 and 4, with one stroke width and without colour (`signs.py`).

## 4. Lawnicons
- **Upstream**: https://github.com/LawnchairLauncher/lawnicons
- **Pinned commit**: `7b6ef5c0340bb3d9e84104b2f92ce04722858937`
- **Licence**: Apache License 2.0 (`Apache-2.0`, compatible with `GPL-3.0`)
- **Copyright**: Lawnchair Team and Lawnicons contributors
- **Used for**: Outlined monochrome brand glyphs (`svgs/`), modified by normalizing viewBox, optical size, stroke weight, monochrome palette, and compositing onto the `Muda-Nothing` circle tile (or dot-matrix grid when `nothing-dots` is selected).

## 5. Win11-icon-theme and Fluent UI System Icons (style `windows`)
`modules/apps/styles/pictures/` holds pictures that lie over the free set of the style `windows`; `modules/apps/styles/windows.json`, "pictures", says for which names.
- `task-manager.svg`: https://github.com/yeyushengfan258/Win11-icon-theme, commit `a5b460a407da143b32f19a503d7fcebb3edf2371`, `src/apps/scalable/utilities-system-monitor.svg`, `GPL-3.0`; its green made blue, its line white and wider.
- `phone-link.svg`: https://github.com/microsoft/fluentui-system-icons (package `@fluentui/svg-icons` 1.1.348, `phone_laptop_32_color.svg`), Copyright Microsoft Corporation, `MIT`; not changed.
- `services.svg`: `modules/services/windows/icons/service-large.svg`, the gear of our program Services, from https://github.com/microsoft/fluentui-system-icons (`settings_32_color.svg`), Copyright Microsoft Corporation, `MIT`; not changed.
- The other names of that table show another picture of the same Win11 set.

## Modifications
All upstream SVGs incorporated into `Muda-Nothing` and `Muda-Nothing-Light` are modified automatically by `modules/icons/filter.py` and `modules/icons/build.py` (2026) to enforce the `docs/ICONS.md` palette, tile geometry, optical size, stroke weight, and whole-pixel dot-matrix grids. The combined work is licensed under `GPL-3.0-or-later`.
