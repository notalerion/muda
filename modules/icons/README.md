# Icons Module (`modules/icons/`)

The icon themes `Muda-Nothing` (dark) and `Muda-Nothing-Light`, after `docs/ICONS.md` and `docs/MODULES.md`. A style that has no recipes keeps the icons of the system.

- `recipes/STYLE.json` (read by `recipes.py`): names, colours and measures. A new style that changes icons is one such file.
- `sources.py`: which icons a set has and which free drawing each is made from. The drawings are in `vendor/`, their origin in `sources.json` and `CREDITS.md`, other names in `data/`.
- `filter.py`: one icon in the look of a style; on top of `svg.py` (cleans what comes from outside, draws it within limits, colours) and `shape.py` (the sign apart from its plate, as a path or as dots).
- `build.py`: the themes in `$XDG_DATA_HOME/muda/icons`, programs installed since, `vendor/` anew from the packs.
- `apply.py` with `hook-*.sh`: the hook. `watch.py` with `systemd/`: a picture as soon as a program is installed; nothing switches it on by itself.
- `signs.py`: the line signs that the panels of `nothing` draw themselves.

Pictures by hand: `~/.config/muda/icons/overrides/nothing/NAME.svg`.
