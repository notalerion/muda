# Icons Module (`modules/icons/`)

Generates and maintains the `Muda-Nothing` (dark) and `Muda-Nothing-Light` (light) freedesktop icon themes according to `docs/ICONS.md` and `docs/MODULES.md`. The `default` style keeps Caelestia and system icons untouched.

## Structure
- `sources.json` / `CREDITS.md` — Pinned upstream commits and preserved free-software notices (`monotile`/Papirus GPL-3.0, `dotware` GPL-3.0, `Arcticons-Linux` GPL-3.0, `lawnicons` Apache-2.0).
- `recipes/*.json` — Data-driven filter recipes (`nothing-line`, `nothing-dots`, `nothing-system-dots`, `nothing-system-line`, `nothing-greyscale`, and `-light` variants). New styles add a JSON recipe without writing code.
- `filter.py` / `dots.py` — Bounded untrusted-SVG sanitizer/renderer, monotile plate/stencil extractor, vector normalizer (exact 56% optical size, 2.0 px stroke), symmetry-preserving whole-pixel dot-matrix filter, and SHA-256 SVG cache.
- `build.py` — Builds `Muda-Nothing` and `Muda-Nothing-Light` under `$XDG_DATA_HOME/muda/icons/`, converts single newly installed apps in <1 s (`convert-one`), syncs new `.desktop` entries (`sync-installed`), resolves strictly inside the theme (`resolve`), and renders contact sheets (`sheet`).
- `apply.py` / `module.json` / `hook-{apply,undo,check}.sh` — `docs/MODULES.md` module engine integration.
- `watch.py` / `systemd/muda-icons-watch.{path,service}` — Event-driven systemd user path trigger (no polling, no resident process; dry-run by default).
- `shaders/dotmatrix.frag` / `qml/NothingRuntimeIcon.qml` — Optional zero-idle-cost `ShaderEffect` for runtime icons without files (tray pixmaps, notification images, album art) with plain-icon fallback.

## Usage
```sh
python3 modules/icons/build.py build
python3 modules/icons/build.py convert-one /usr/share/applications/foo.desktop
python3 modules/icons/build.py sheet --output build/shots/icons-nothing.png
python3 modules/icons/watch.py enable          # dry-run; pass --yes to install
```
