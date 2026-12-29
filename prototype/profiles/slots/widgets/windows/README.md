# Widgets Board (Windows 11 style)

## Study & Design (`upstream/win-ref/widgets-1.jpg`, Windows 11 24H2/25H2)
- Left-attached Acrylic flyout (`WBarAttachedPanelContent`, `revealFromLeft: true`, 684 px inner width in 2-column landscape, single-column in portrait, 12 px outer/card radius, 20 px outer padding, 14 px card gap).
- Header matches Windows 11: date line (`MMMM d`) above a 22 px time-of-day greeting (`Good morning` / `Good afternoon` / `Good evening`, personalized with first name when `services.system.displayName` is set), right-hand toolbar with Refresh, Settings gear menu, and 32 px circular user picture (`services.system.avatar` or user badge), plus a `Widgets` sub-header with `+` menu to pin/restore widgets; hardware stats/uptime subscriptions are acquired only while open and released to 0 on close.
- Cards (12 px radius, 18/16 px inner margins, `...` options menu on every card for `Small` / `Medium` / `Hide widget`):
  - **Weather**: atmospheric sky-blue gradient adapted to condition, day/night, and dark/light mode (`#194A84 -> #102F58` / `#153259 -> #0D203B` in dark, `#AED7F7 -> #D5ECFD` in light; neutral fallback when offline), city header with chevron, 48 px 3D weather icon, 38 px hero temperature, condition + `H/L` range, 5-day translucent glass forecast strip, and interactive `See full forecast` button toggling detailed metrics.
  - **Calendar**, **System** (CPU/RAM/Battery/Network meters + `hasPerformanceProfile`-gated power mode), and **Media & Activity** (no news/stocks cards without live feeds).

## Reused Work & Icon Licences
- Panel slide container and calendar/control primitives adapted from `end-4/dots-hyprland` (`GPL-3.0`).
- Weather icons (card header 18 px, hero 48 px, and 5-day forecast 22 px): `microsoft/fluentui-emoji` 3D/Color weather set (`MIT`, `styles/windows/icons/weather/LICENSE-MIT.txt`), shared with taskbar and lock screen via `WIcons.weatherPicture`.
- Card header & notification app icons: `WAppIcon` (`Muda-Windows-Private` if imported, otherwise `Win11-icon-theme`, `GPL-3.0`).
- Flat UI button glyphs (`arrow-clockwise`, `settings`, `person`, `add`, `more`, `pin-off`, `checkmark`, `chevron-right`, `caret-up`, `caret-down`, `previous`, `play`, `pause`, `next`, `speaker`, `alert`, `open`, `cloud-off`): `microsoft/fluentui-system-icons` (`MIT`, `styles/windows/icons/LICENSE-MIT.txt`).
