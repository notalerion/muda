# Motion: times and curves
One place per style: `styles/<style>/Motion.qml` (numbers) and `PanelMotion.qml` (these numbers for `shell/pieces/PanelWay.qml`, the way of a panel in and out). Parts hold no numbers for opening and closing. A part writes no curve: in `windows` it takes `Move { ms: 250; curve: Motion.enter }`, `Fade {}` or `ColorFade {}`, in `nothing` `Slide {}` or `glyph/Glide {}`; they follow the speed by themselves. `default` keeps Caelestia's own. Windows of programs: `hypr/profiles/windows.lua` and `nothing.lua`, `default` in `hypr/hyprland/animations.lua`.

## Measured on Windows 11
Two recordings at 60 fps, 1080p (YouTube, channel Tech Based: `N6gCCnpkfeQ`, 25H2, July 2026; `XfZn52GV3Q8`, 26H2, October 2026). Every frame compared with the picture before or after the movement; numbers are the upper edge of the panel in pixels. It rests at 72 and is away at 1032. The recorder drops or repeats single frames, so times are good to about one frame. Only the numbers are kept here, no pictures.

|What|Upper edge or size, one value per new picture|Result|
|---|---|---|
|Start opens|466, 338, 258, 192, 144, 88, 72|fits 250 ms on 0,0,0,1. Solid, no fade; comes from behind the taskbar|
|Search opens|646, 340, 192, 144, 110, 72|the same|
|Start closes|72, 76, 88, 108, 142, 242, 322, 592, away|fits 167 ms on 1,0,1,1. Solid until it is gone|
|Search closes|76, 84, 102, 128, 176, 230, 304, 572, away|the same; the curve gives 75, 86, 106, 135, 178, 235, 318, 431, 603|
|A window opens (Settings)|width 1242, 1288, 1320, 1344, 1362, 1372, 1382, ... 1408|0.88 of the size in the first picture seen; about 0.83 at the start, 250 ms, 0,0,0,1. Seen fully after 4 to 5 frames|

Not found in these recordings, so not measured: quick settings, notification centre, calendar, Task View, Alt+Tab, volume, toast, tooltip, closing, minimising, maximising and snapping of windows. They use Microsoft's published values (83, 167, 250 ms) and the curve for opening above.

**Closing is ours, not Windows'** (ticket 184): 1,0,1,1 stands almost still for the first half, and the owner felt that as a lag. Everything closes in 120 ms (windows of `default` 130) on a curve that moves from the first picture on.

**Minimising** (G33): the compositor takes one picture of the window and lets it fly into its button, in 1.6 times the closing time of the style and on its closing curve; back the window itself grows out of the button as it does when it opens (`windowsIn`). `plugins/minimize-request/flight.cpp`. The bars tell where the buttons stand (`shell/pieces/ButtonPlaces.qml`); a window without a button uses the middle of the bar's edge. Animations off: none.

## How PanelMotion works
- The panel is mapped away from its place, nearly transparent, so everything is loaded and drawn. It starts after the first picture was shown (`frameSwapped`), or after 250 ms if none comes.
- A late picture counts for at most 34 ms, so a slow start does not swallow the way.
- `open()` and `close()` halfway turn round from the place it has.
- `follow(at)` after `open()`: the fingers on the touchpad move it (docs/SLOTS.md, Swipes); `settle()` runs the rest of the way, `close()` goes back.
- `solid`: no fade, for panels that come from behind the taskbar or the edge of the screen.
- Speed (Settings, Accessibility): calm 1.5, normal 1, quick 0.7; animations off is 0: the panel stays in its place and only fades. It is Caelestia's `appearance.anim.durations.scale`, given to the parts as `services.system.motionScale` and to Hyprland with `set_speed` in `hypr/hyprland/animations.lua`.
