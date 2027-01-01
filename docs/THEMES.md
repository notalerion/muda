# Themes: the reference

Muda is two things. The **system** does the work: network, sound, screens, windows, notifications, updates, search,
settings, widgets. A **theme** (in Settings also: a style) only decides how all of it looks and where it stands. `default`,
`nothing` and `windows` are three themes on one system.

**You want to make one: [CREATE-A-STYLE.md](CREATE-A-STYLE.md)** leads through it step by step. This page holds what that
one leaves out: setups, every file of a theme, the key `look`, and how to copy a whole part. What a part gets from the
system: [SLOTS.md](SLOTS.md). The theme in the examples here is called `ember` and is made from `windows`.

## Setups: what is on a theme
A theme is how everything is drawn; a **setup** is what you put on it: widgets, wallpaper, colours, pointer and taskbar.
Each theme wears one setup, and whatever you change is kept in the one it wears. Settings > Styles (Themes, in the style
windows) makes, names, links and removes them; the editor of the desktop widgets switches among them. A part that is
switched off in a setup stays as it was when the setup is put on.

```sh
call() { qs ipc --pid "$(cat "$XDG_RUNTIME_DIR/muda-shell.up")" call "$@"; }
call setups list         # or: next, wear NAME, create NAME
```

They live in `~/.config/muda/setups.json`; the code is `shell/profiles/services/setups.qml`.

## Every file of a theme

Make only what you want to be different; the rest comes from the theme in `extends`. How to begin:
[A style in ten minutes](CREATE-A-STYLE.md#a-style-in-ten-minutes).

|What|File|
|-|-|
|Colours, dark or light, which parts|`prototype/profiles/profiles/ember.json`|
|A part of the screen: bar, start menu, lock ...|`prototype/profiles/slots/<part>/ember/`|
|What your parts share: buttons, letters, icons, colours|`prototype/profiles/styles/ember/`|
|**The Settings app**|`prototype/profiles/styles/ember/settings/`|
|Windows: borders, corners, gaps, blur, animations, title bar, keys|`hypr/profiles/ember.lua`|
|Terminal colours|`modules/terminal/kitty/themes/ember.conf`, and `ember-light.conf`|
|The line you type in|`modules/shell-prompt/zsh/prompts/ember.zsh`|
|**The picture and facts of a new terminal** (fastfetch)|`modules/fetch/configs/ember.json`, `modules/fetch/logos/ember.txt`|
|Names and icons of programs, which one opens for what|`modules/apps/styles/ember.json`|
|Icons, pointer, letters and colours of other programs (GTK, Qt), and under `terminal` the letters, edge and opacity in foot, Alacritty, WezTerm and Ghostty|`themes/profiles/ember.json`|
|The file manager|`modules/files/styles/ember/`, or `~/.config/muda/modules/files/styles/ember/`, see below|

More than the guide says:

- **The file manager**: without a folder of yours it looks as in the theme you extend, else as Dolphin comes. With one, each key and
  file you leave out comes from there, and in the end from `modules/files/styles/usual.json`. `explorer.json` is the look of the
  window (`plugins/explorer`), `dolphin.json` the rest: `name`, `columns` and `columnWidths` of the details, `rowIcon` (size by the
  beginning of the icon theme's name, `""` for any), `dolphinrc` (groups and keys of Dolphin itself), `markKeepsText`, `properties`
  (our own window for Properties), `likeExplorer` (opens on Home), `blackFolders`. A theme with a folder of its own also
  keeps its own views of folders; they begin anew, not with those of the theme it extends. Beside them, when you want: `toolbars.rc` (only the toolbars) or a whole `dolphinui.rc`, `dolphin.qss`, `icons/`.
  Icons, letters and colours come from `themes/profiles/ember.json`.
- **Konsole** takes its colours from the terminal colours and the rest from `terminal` in `themes/profiles/ember.json`.
  `"privatePictures": true` in `modules/apps/styles/ember.json` lets programs see the user's own Windows icons and sounds.
- **Windows** (`hypr/profiles/ember.lua`): besides `config`, `apply` and `restyle` there are `animations`, `layer_rules`,
  `window_rules`, `titlebar_height` and `undo`. The tables are put back by themselves; what else `apply` does, `undo` undoes.
  Values alone are enough for the rest: `frame` (borders, title bar, shadow for dark and light), `glass` (blur behind panels),
  `loose_windows` (windows lie loose, edges snap), `keys` (`"windows"` or `"shared"`). `hypr/profiles/windows.lua` uses all of them.
- **The line you type in**: `$_MUDA_LAST_DURATION` is how long the last command took. If your file changes more than `PROMPT`
  and `RPROMPT`, a function `_muda_prompt_leave` puts it back.
- **fastfetch**: a line with an `"id"` can be switched off or renamed in Settings.

## The look of programs: the key `look`

Services, Store, the file tools, the widgets and the small windows of the shell read what they look like from the key
`look` of `prototype/profiles/profiles/<theme>.json`. No program asks which theme is on.

```json
{
  "name": "ember",
  "extends": "windows",
  "tokens": { "accent": "#ff7a1a" },
  "look": {
    "colours": { "base": ["#1c1210", "#fff6f0"], "text": "#ffe9dc" },
    "shape": { "card": 14 }
  }
}
```

Write only what is different. What is missing comes from the theme in `extends`, and in the end from `default`; a colour
that is not `#rrggbb` or `#aarrggbb` counts as missing.

|Key|What|
|-|-|
|`face`|which ready drawing of a program's window is used: `default`, `nothing` or `windows`|
|`colours`|the colours, table below|
|`accents`|`{ "#0078d4": ["#4cc2ff", "#0067c0"] }`: for this accent exactly these shades, dark and light, where the source is `accent.readable`|
|`fonts`|`text`, `titles`, `numbers`, `labels`, `cards` (widgets), `mono`: each a list, a file below `styles/` first (`"nothing/fonts/SpaceMono-Regular.ttf"`), then families (`"Rubik"`), the first that is there. All but `mono` fall back to `text`|
|`shape`|numbers, table below|
|`ownTitle`|`true`: the title stands in the frame of the window, not large inside it|
|`borders`|`true`: cards, buttons and fields have a thin line, and small controls are square rather than pills|
|`dots`|`true`: titles and numbers in heavy letters, labels in small capitals, main buttons in the colour of the text|
|`icons`|`fluent`, `dots`, or `""` for the symbols of Caelestia|

A colour is `"#rrggbb"`, or `[dark, light]`, or `[dark, light, source]`. The source, when it is there, wins over the two:

|Source|What|
|-|-|
|`accent`|the accent the user chose, else that of the theme|
|`accent.readable`|the same, lighter on dark and darker on light|
|`greys.NAME`|the palette chosen in Settings: `bg` `surface` `raised` `border` `quiet` `muted` `fg`|
|`scheme.NAME`|the palette Caelestia makes from the wallpaper, as `scheme.surface`. Only while `base` has such a source too, so that own and foreign colours do not mix|

`"scheme.onSurface 8%"` is that colour, 8 % opaque.

|Colour|For|
|-|-|
|`base`, `content`, `sheet`|the window, an area in it, and the area that holds a long list|
|`card`, `cardLine`, `cardHover`|a card, its edge, a row or button on it under the pointer|
|`tile`|a plate inside a card|
|`control`, `stroke`|a field or button, and its edge|
|`line`|between two rows or areas|
|`menu`|menus and what lies over the window|
|`menuShadow`|the shadow around the menus of our programs; clear in `default`, so none is drawn|
|`text`, `dim`, `off`, `quiet`|words: normal, less important, switched off, hardly there|
|`hover`, `pressed`|laid over a row; may be see-through|
|`accent`, `accentInk`|the main button and what is chosen, and the words on it|
|`mark`|the one point of colour: a tick, a number, a weather sign|
|`bad`, `good`|failed, in order|
|`dotOff`|a dot that is not lit|

A `base` of your own does not change the other grounds: `content`, `sheet`, `card`, `tile`, `control` and `menu` stay those of
the theme you extend until you write them too. Without `sheet` the lists of Task Manager and Services stay grey or white,
without `tile` the plate behind an icon in the Store.

A drawing that needs a shade between two of these asks `modules/twins/kit/Look.qml`: `shade(role, dark, light)`, or
`shades({ name: [role, dark, light] })` for many. In the shipped look of its face it is exactly the colour given; in a style
with another `base`, `text` or that role it lies as far from the role towards the text as before. `underText(colour, ground)`
takes back a colour until the text on it has a contrast of 4.5, `ownGround` says that the ground is not the shipped one. A
program with one drawing sets `drawnFor` to the face it was drawn for: its shades are measured from that shipped look, its
colours and letters are those of the style in use, whichever that is.

|Shape|For|
|-|-|
|`panel`, `card`, `row`, `tile`, `field`, `small`, `button`|corners: widget, card, row, plate in a card, field, small part, button (99: round)|
|`control`|height of a button or field|
|`text`, `title`|size of the letters and of the large title|
|`margin`|from the edge of the window to what is in it|

## Copy a whole part

The guide makes [a part from nothing](CREATE-A-STYLE.md#a-part-of-the-screen). To start from a finished one instead:

    cd prototype/profiles
    cp -r styles/windows styles/ember
    cp -r slots/bar/windows slots/bar/ember
    grep -rl styles/windows styles/ember slots/bar/ember | xargs sed -i 's#styles/windows#styles/ember#g'
    grep -rn '"windows"' styles/ember slots/bar/ember      # names inside the code: change those that mean the theme

and in `ember.json`

```json
"slots": { "bar": { "impl": "ember", "tokens": { "thickness": 60, "radius": 4, "showWidgets": true } } }
```

- Do not leave a path to `styles/windows` behind: colours would come from two places and the bar stays blue.
- A part with a new `impl` does not take over the `tokens` of the old one: write down all you need.
- The names of all parts: [SLOTS.md](SLOTS.md#the-slots).

## Copy the Settings app

`styles/<theme>/settings/Kit.qml` is the start: colours, letters, measures, icons, `accentColors`. Changing it alone gives
the same pages another face. Beside it:

|File|What|
|-|-|
|`WindowFrame.qml`, `NavPane.qml`, `nav/`|the window and its list of pages|
|`PageBase.qml`, `ToggleRow.qml`, `SelectRow.qml`, `SliderRow.qml` ...|the rows every page is made of|
|`pages/PageTable.qml`|a `StylePages` (`shell/pieces`): numbers, where a page hangs, the pages of its own; the rest comes from `PageRegistry.qml`|
|`pages/*.qml`|the pages|

Copy `styles/windows` or `styles/nothing` as above. A small kit from nothing, and what comes when there is none:
[The Settings app](CREATE-A-STYLE.md#the-settings-app). Every piece and what it gets: [SETTINGS.md](SETTINGS.md).

## Where names are still written in the code

A theme works without these. For one that shall be complete, look here:

|Where|What|
|-|-|
|`shell/modules/firststart/steps/style.qml`|the three cards of the first start|

The whole list, with what is still to do: [LAYERS.md](LAYERS.md#over-the-border-and-why).

## Before you share it

Checking and what went wrong: [When something is wrong](CREATE-A-STYLE.md#when-something-is-wrong). Then:

- Change to `default` and back twice: nothing of yours may stay behind. Look at it light and dark, and on two screens.
- Icons and letters only with a licence that lets you pass them on; put the licence beside them.
