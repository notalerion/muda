# Widgets

One folder per widget (`widget.json`, `Widget.qml`, icon). How to make one: `docs/WIDGETS.md`.

- `engine/`: catalog, file, alarms, board, gallery, desktop, `Arrange.qml` (Edit desktop). `Engine.qml` is loaded by the service `widgets`
- `kit/`: building blocks that look right in the three styles
- `entries.py`: the calendar of the user, one .ics file, written whole or not at all, the copy before beside it as `.personal.ics.before`; calendars from the web, which are only read
- `widgets.py`: folders, feeds, zones, matches; http and https only, 5 MB at most, nothing goes out before a widget needs it
- `~/.local/state/muda/widgets.json`: what is on the board and desktop, and its data. A damaged file is set aside, not overwritten. While the screen of a widget is away it is shown on another one; where it is moved there is `desktop.guest`, its own place stays for the day the screen is back

Used from: `prototype/profiles/slots/widgets/{windows,nothing}` and `shell/modules/dashboard/Widgets.qml` (default).

## Pictures

|Where|From|Licence|
|-|-|-|
|`kit/fluent`, `icon.svg`|microsoft/fluentui-system-icons|MIT, `kit/fluent/LICENSE-MIT.txt`|
|`icon.png`, `kit/weather/fluent`|microsoft/fluentui-emoji (3D)|MIT, same text|
|`kit/fonts`|Syncopate (Apache-2.0), Italiana, Bebas Neue, Pixelify Sans (OFL-1.1), from google/fonts|texts beside them|
|`kit/pixel`|hackernoon/pixel-icon-library|MIT, text beside them|
|`kit/dots`, `kit/weather/dots`|dotware nothing-dots|GPL-3.0-only|

`blockhud` has the arrangement of d-meloper/dmelopers-block-hud (MIT), none of its pictures.

Matches: openligadb.de (ODbL). Weather: the service of the shell. Shares: no free source without a key was found, so there is none.

`preview.png` beside a `Widget.qml` (440 x 292, transparent) is shown in "Add widgets" in place of the living widget. Only for those whose shaders take a second or more the first time without a good graphics card.
