# Nothing Icon Set Rules (`Muda-Nothing` / `Muda-Nothing-Light`)

`Muda-Nothing` (dark) and `Muda-Nothing-Light` (light) are generated freedesktop icon themes built by `modules/icons/` from free upstream icon sources (`CREDITS.md`). No Nothing Technology Limited fonts, logos, or artwork are included. The `default` style keeps Caelestia and system icons untouched.

## Palette
- Strictly monochrome: black, white, and neutral greys (`R == G == B`).
  - Dark (`Muda-Nothing`): tile `#1e1e1e`, primary ink `#f2f2f2`, muted `#8c8c8c`, folders `#1a1a1a`–`#4a4a4a`, files perceptual greyscale.
  - Light (`Muda-Nothing-Light`): tile `#e5e5e5`, primary ink `#0b0b0b`, muted `#6e6e6e`, folders `#2b2b2b`–`#6e6e6e`, files perceptual greyscale.
- Accent red **`#D71921`** is allowed **only** for a single live or urgent mark (muted cross, critical battery, charging bolt, alert/error badge, active notification dot) — never decoration, borders, or brand colour.

## Geometry & Optical Consistency
- **Tile**: Single circle shape (`r = 22` on a `48x48` canvas, 4% outer margin). Used for applications and menu categories.
- **Optical size**: Every app symbol is normalized to `56%` of canvas width/height (`26.88 px` on `48x48`, measured ink bounding box within `±5%`) and optically centred.
- **Stroke weight**: Uniform `2.0 px` on `48x48` (`4.2%` of canvas) with round caps and joins for line symbols.
- **Folders, files, devices**: No tile. Folders use black monochrome variants; mimetypes use perceptual greyscale; devices, emblems, and standalone status icons use clean monochrome silhouettes in their own shape.
- **Brands**: Keep brand marks recognisable — prefer clean outlined glyphs (`lawnicons`, `Arcticons-Linux`) before automatic plate/stencil conversion (`monotile`).

## Line vs Dot-Matrix Grid
- **Default**: App icons use `line` (crisp monochrome symbol on the circle tile); `dots` is selectable per style or per app. System icons (actions, status, panel, tray, menus, buttons) use dot-matrix.
- **Grid by size**: Dot-matrix renders on a whole-pixel grid at **24 px** and **32 px** (`24x24` and `32x32` directories, selectable density `24` or `32`, odd stroke of whole dots where 1 dot suffices so bilateral symmetry stays symmetric). At **16 px** (below 24 px), a plain line version is emitted so icons never turn to mush.
- **Filter & cache**: A style has its recipes as data (`modules/icons/recipes/STYLE.json`); one without that file leaves the icons as they are. Filtered SVGs are written once and cached by SHA-256 of `(source + recipe)` so apps pay zero runtime cost. Untrusted SVGs run with size, CPU, memory, and local/network isolation limits.
- **Programs in the panels** (`glyph/AppSign`: launcher, bar, notices): a sign of the font, else a finished line from `glyph/signs.json` (Arcticons-Linux, lawnicons; written by `modules/icons/signs.py UPSTREAM OUT`), else the program's own picture through `glyph/Tone`: grey, its strongest part at the ink of the theme. Desktop icons pass through `Tone` too.

## Precedence & Updates
- Precedence (highest first): user hand-picked override (`~/.config/muda/icons/overrides/nothing/`) -> per-app style setting (`line` | `dots` | `original`) -> `@apps-` role map -> `Muda-Nothing` / `Muda-Nothing-Light` -> inherited system theme (`breeze-dark`/`breeze`, `Adwaita`, `hicolor`).
- Programs installed since get their icon at the next start or change of style, beside the desktop; at once with `modules/icons/watch.py enable` (systemd watches the folders, nothing of ours stays running).

## The style `windows` without the owner's Windows files
An installed Muda has the free set `Win11` only. Where its picture is wrong, `modules/apps/styles/windows.json` names a better one under `pictures`: icon name -> a file of `modules/apps/styles/pictures/` or a path inside the set. `modules/apps/apply.py` lays them over the set in `muda/apps/current/icons`, first in `XDG_DATA_DIRS`, so bar, title, Start, switcher and the programs themselves show the same. A private set of the owner still wins. In `nothing` the same is done by a hint in `modules/icons/data/aliases.json`.
