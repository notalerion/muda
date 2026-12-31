# `styles/nothing` — Glyph Visual Primitives

Shared QML primitives for `nothing` profile parts (`slots/*/{nothing}/Surface.qml`), adapted from `upstream/glyph-rice` (GPL-3.0) without global singletons, fixed 1920x1080 coordinates, or idle timers.

Parts import `"../../../styles/nothing"`.

## The pieces of the original: `glyph/`

`import "../../../styles/nothing/glyph"`. Files of `upstream/glyph-rice` with their names and properties, so that its other files can be
taken whole: `Theme` (singleton), `Num`, `Lb`, `Icon`, `Ring`, `Seg`, `Art`, `Controls`, `Dm`, `Stage`, `Notch`, `Pile`, `Orb`, `Wall`.
Once in each Surface: `Skin { tokens: root.tokens; services: root.services }`. Instead of `Rules.moving`: `Theme.moving`; instead of `Sys`,
`Media`, `Weather`: `Theme.services`. New parts use these; the `Glyph*` below stay until the last part has moved.
`fonts/GlyphIcons.ttf`: the signs U+F0001 to F1AF0 of JetBrainsMono Nerd Font (OFL-1.1), Material Design Icons (Apache-2.0).

## Components

- `GlyphFonts.qml` (`QtObject`)
  - Loads bundled SIL OFL-1.1 font files from `styles/nothing/fonts/` (`Doto[ROND,wght].ttf`, `SpaceGrotesk-Regular.otf`, `SpaceGrotesk-Medium.otf`, `SpaceMono-Regular.ttf`, accompanied by `fonts/OFL.txt`) via `FontLoader`.
  - Readonly family names: `dot` (`Doto`, falling back to `Space Mono` until loaded), `ui` (`Space Grotesk`), `mono` (`Space Mono`).
- `GlyphPalette.qml` (`QtObject`)
  - Input: `tokens` (`var`, merged profile + slot tokens including `mode`: `"dark"` | `"light"`).
  - Readonly colors: `bg`, `s1`, `s2`, `s3`, `mute`, `grey`, `fg`, `ink`, `accent` (`#d71921` default), `danger`, `light` (`bool`), `glideMs` (`int`).
  - Method: `fade(color, alpha)`.
- `GlyphNum.qml` (`Text`)
  - Dot-matrix display numerals and words (`GlyphFonts.dot` with `ROND: 100, wght: 900`, `Text.PlainText`, tight vertical lead).
  - Properties: `px` (`int`, default `44`), `lead` (`real`, readonly), plus standard `Text` properties (`text`, `color`).
- `GlyphLabel.qml` (`Text`)
  - Uppercase tracked monospace metadata label (`GlyphFonts.mono`, `Text.PlainText`).
  - Properties: `px` (`real`, default `12`), plus standard `Text` properties (`text`, `color`).
  - Circular ring of `count` LED dots lit clockwise from 12 o'clock by fraction `value` (`0..1`).
  - Properties: `count` (`int`, default `44`), `value` (`real`, default `1.0`), `dotSize` (`real`, default `6`), `onColor`, `offColor`, `animated` (`bool`, gated on `visible`).
- `GlyphSegments.qml` (`Grid`)
  - Segmented LED bar (horizontal or bottom-up `vertical`) lit by fraction `value` (`0..1`).
  - Properties: `count` (`int`, default `10`), `value` (`real`), `vertical` (`bool`), `gap` (`real`), `onColor`, `offColor`.
- `GlyphDotAvatar.qml` (`Item`)
  - Circular 7x7 halftone dot-matrix user badge with optional centered `initial` glyph.
  - Properties: `fgColor`, `dimColor`, `accentColor`, `initial` (`string`), `activeAccent` (`bool`).
- `GlyphWindowCard.qml` (`Item`)
  - One window as a picture with its icon, title, close button and menu, for the task view and the bar.
  - Inputs: `services`, `theme`, `toplevel`, `previewSize`; answers `activateRequested()`.
- `GlyphTheme.qml` (`QtObject`)
  - Mode-reactive wrapper over `GlyphPalette` + `GlyphFonts` that tracks `services.profile.mode` and switches cleanly between dark and light ramps even when inherited profile tokens carry dark values.
  - Inputs: `tokens`, `services`. Exposes the `GlyphPalette` color ramp, `fonts`, `light`, `glideMs`, and `fade(color, alpha)`.
- `GlyphAppIcon.qml` (`Item`)
  - Circular monochrome app badge resolving `services.apps.iconFor(iconName)` / `Quickshell.iconPath` with a Doto dot-matrix monogram fallback.
  - Properties: `services`, `iconName`, `fallbackLabel`, `plateColor`, `borderColor`, `fgColor`, `badgeSize`, `active`.
