# Task View (Windows 11 style)

## Study & Design (`upstream/win-ref/taskview-1.jpg` / `taskview-1.png`, Windows 11 24H2)
- Full-screen overlay above a downsampled blurred wallpaper backdrop (`ExclusionMode.Normal` so the 48 px taskbar remains visible and interactive underneath); opens over 220 ms (`easeIn`) and closes over 180 ms (`easeOut`) or immediately on desktop switch.
- Upper grid arranges current-desktop and minimized windows in aspect-preserved 8 px rounded cards (40 px header, 16 px app icon, 14 px regular title formatted via `services.apps.formatTitle`, hover-only 28x28 rounded-rectangle `CloseButton`, right-click `WMenu`, and drag-to-desktop `DragHandler`).
- Bottom virtual-desktop strip (8 px radius; thumbnails 16.3 % of the screen wide, in its proportions) slides up from the bottom edge, showing live mini desktop previews with a 32x3 px accent pill (`#4CC2FF` dark, `#0067C0` light) under the active desktop and a `+ New desktop` card. Only desktops that exist; a click on a name writes a new one, the cross closes. A drag past the edge should go to the other screen; it does not yet (docs/fixes/25).

## Reused Work & Icon Licences
- Adapted from `end-4/dots-hyprland` (`modules/waffle/taskView/*`, `GPL-3.0`).
- App icons: resolved through `WAppIcon` / `services.apps.iconFor` (`Muda-Windows-Private` locally if imported, otherwise `Win11-icon-theme`, `GPL-3.0`).
- Flat UI control glyphs (`dismiss`, `add`, `checkmark`): `microsoft/fluentui-system-icons` (`MIT`, `styles/windows/icons/LICENSE-MIT.txt`).
