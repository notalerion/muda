# `styles/nothing` — Glyph Visual Primitives

Shared QML primitives for `nothing` profile parts (`slots/*/{nothing}/Surface.qml`), adapted from `upstream/glyph-rice` (GPL-3.0) without global singletons, fixed 1920x1080 coordinates, or idle timers.

Parts import `"../../../styles/nothing"`.

## The pieces of the original: `glyph/`

`import "../../../styles/nothing/glyph"`. Files of `upstream/glyph-rice` with their names and properties, so that its other files can be
taken whole: `Theme` (singleton), `Num`, `Lb`, `Icon`, `Ring`, `Seg`, `Art`, `Controls`, `Dm`, `Stage`, `Notch`, `Pile`, `Orb`, `Wall`.
Once in each Surface: `Skin { part: root }`. Instead of `Rules.moving`: `Theme.moving`; instead of `Sys`,
`Media`, `Weather`: `Theme.services`. New parts use these; the `Glyph*` below stay until the last part has moved.
`fonts/GlyphIcons.ttf`: the signs U+F0001 to F1AF0 of JetBrainsMono Nerd Font (OFL-1.1), Material Design Icons (Apache-2.0).

## Components

- `GlyphNum.qml` (`Text`)
  - Dot-matrix display numerals and words (`GlyphFontStore.dot` with `ROND: 100, wght: 900`, `Text.PlainText`, tight vertical lead).
  - Properties: `px` (`int`, default `44`), `lead` (`real`, readonly), plus standard `Text` properties (`text`, `color`).
- `GlyphLabel.qml` (`Text`)
  - Uppercase tracked monospace metadata label (`GlyphFontStore.mono`, `Text.PlainText`).
  - Properties: `px` (`real`, default `12`), plus standard `Text` properties (`text`, `color`).
- `GlyphDotAvatar.qml` (`Item`)
  - Circular 7x7 halftone dot-matrix user badge with optional centered `initial` glyph.
  - Properties: `fgColor`, `dimColor`, `accentColor`, `initial` (`string`), `activeAccent` (`bool`).
- `GlyphWindowCard.qml` (`Item`)
  - One window as a picture with its icon, title, close button and menu, for the task view and the bar.
  - Inputs: `services`, `toplevel`, `previewSize`; answers `activateRequested()`.
- `GlyphTheme.qml` (`QtObject`), inside `Theme`; a part reads `Theme` and has none of its own
  - Inputs: `tokens`, `services`. Light or dark as `services.profile.mode` says, the greys from the tokens when they are of that mode.
  - Colours: `bg`, `s1`, `s2`, `s3`, `mute`, `grey`, `fg`, `ink`, `accent`, `danger`; `light`, `fonts` (`dot`, `ui`, `mono`), `fade(color, alpha)`.
- `GlyphAppIcon.qml` (`Item`)
  - Circular monochrome app badge resolving `services.apps.iconFor(iconName)` / `Quickshell.iconPath` with a Doto dot-matrix monogram fallback.
  - Properties: `services`, `iconName`, `fallbackLabel`, `plateColor`, `borderColor`, `fgColor`, `badgeSize`, `active`.
