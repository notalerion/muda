# Alt+Tab (Windows 11 style)

## Study & Design (`upstream/win-ref/alttab-1.jpg`, Windows 11 24H2)
- Centered Acrylic overlay panel (`Looks.radius.large` = 8 px, 60 px inner padding, 24 px card spacing) that scales in from 0.96 -> 1.0 over 140 ms (`Looks.transition.easing.bezierCurve.easeIn`) and unmaps immediately on commit so compositor focus transfers without `follow_mouse` interference.
- Each window card has a 42 px header (16 px app icon, 12 px regular title formatted via `services.apps.formatTitle`, 26x26 hover-only rounded-rectangle `CloseButton` with 10 px `dismiss` glyph) above a full-bleed live `ScreencopyView` thumbnail masked to 8 px bottom corners.
- Active selection is drawn as a separate 4 px accent ring (`#4CC2FF` dark, `#0067C0` light) offset outside the card; hover is ignored until genuine pointer motion (> 3 px) after open; ordering follows live MRU focus history (`mruStamps` + `focusHistoryId`) with `selectedAddress`-backed stability.

## Reused Work & Icon Licences
- Panel/control primitives adapted from `end-4/dots-hyprland` waffle theme (`GPL-3.0`).
- App icons: resolved per active style through `WAppIcon` / `services.apps.iconFor` (`Muda-Windows-Private` locally if imported, otherwise `Win11-icon-theme`, `GPL-3.0`).
- Flat UI control glyphs (`dismiss` on hover close button, `desktop` empty-state glyph): `microsoft/fluentui-system-icons` (`MIT`, `styles/windows/icons/LICENSE-MIT.txt`).
