# `slots/widgets/nothing` — Nothing/Glyph Widgets Board

## Icons & Licences

Weather condition dot-matrix SVGs in `icons/` (`sun.svg`, `moon.svg`, `partly.svg`, `cloudy.svg`, `fog.svg`, `rain.svg`, `snow.svg`, `storm.svg`, `offline.svg`) are taken from the upstream ticket-47 Nothing icon pack:

- Source: `BocchiTheRockEnjoyer/dotware` (`upstream/pieces/dotware/icons/nothing-dots/tray/weather-*-symbolic.svg`)
- Licence: GPL-3.0-only (same licence as `muda`)
- Mapping:
  - `sun.svg` ← `weather-clear-symbolic.svg`
  - `moon.svg` ← `weather-clear-night-symbolic.svg`
  - `partly.svg` ← `weather-few-clouds-symbolic.svg`
  - `cloudy.svg` ← `weather-many-clouds-symbolic.svg`
  - `fog.svg` ← `weather-fog-symbolic.svg`
  - `rain.svg` ← `weather-showers-symbolic.svg`
  - `snow.svg` ← `weather-snow-symbolic.svg`
  - `storm.svg` ← `weather-storm-symbolic.svg`
  - `offline.svg` ← `weather-none-available-symbolic.svg`

Application and notification icons come from the active system/style icon theme via `GlyphAppIcon` (`services.apps.iconFor` / `Quickshell.iconPath`).
