# Make a widget in 5 minutes

A widget is one folder with two files. It appears in all three styles (`default`, `nothing`, `windows`): the frame, the
title, the menu, the sizes, the colours and the settings page come by themselves.

    ~/.config/muda/widgets/water/
        widget.json     what it is
        Widget.qml      what it shows
        icon.svg        optional (or icon.png), for the title in `windows`

Those that come along lie in `modules/widgets/`, one folder each, and are good examples. A folder of yours with the same
name wins. New folders are seen when the shell starts.

## A whole example: glasses of water

`widget.json`

```json
{
  "name": "Water",
  "description": "Glasses of today",
  "symbol": "water_drop",
  "sizes": ["small", "medium"],
  "settings": [
    { "key": "goal", "type": "choice", "default": 8, "label": "Goal",
      "choices": [{ "value": 6, "label": "6 glasses" }, { "value": 8, "label": "8 glasses" }] }
  ]
}
```

`Widget.qml`

```qml
import QtQuick
import "../kit"

Item {
    id: root

    property var w                                       // everything comes from here
    readonly property string today: new Date().toDateString()
    readonly property int glasses: root.w.store.day === root.today ? root.w.store.glasses : 0

    Column {
        anchors.centerIn: parent
        spacing: 8

        Num { text: root.glasses; px: root.w.small ? 32 : 56 }
        Meter { width: 200; value: root.glasses / root.w.settings.goal }
        Btn {
            main: true
            icon: "add"
            text: root.w.tr("One more")
            onClicked: root.w.save({ day: root.today, glasses: root.glasses + 1 })
        }
    }
}
```

Start the shell again, open the widgets, "Add widgets", Water.

## widget.json

|Key|What|
|-|-|
|`name`, `description`|English; translated where the shell has the words|
|`symbol`|a name from Material Symbols, for the title in `default` and `nothing`|
|`sizes`|of `small` (300 x 146), `medium` (300 x 304), `large` (300 x 462). The first is the usual one|
|`settings`|`key`, `type` (`bool`, `choice`, `text`, `folder`), `default`, `label`, `hint`, and `choices` for `choice`|

## A free widget: the same in every style

`"free": true`, with a `width` and `height` in pixels instead of `sizes`. No card, no title, no style: it stands on the
wallpaper as you draw it. Letters come from `Ink` (`face`: `wide`, `thin`, `tall`, `tech`, `pixel`; `tone`: a colour), the time
from `Now`. Give it a setting `tone`, so that it can be read on any wallpaper. Examples: `horizon`, `elegance`, `bars`,
`playing`, `rings`, `cyberclock`, `cyberstats`.

Pixel art: add `"grid": 3`. Then `width`, `height` and everything inside are pixels of the drawing, each 3 x 3 on the screen,
and other sizes are whole numbers too, so nothing is ever blurred. Letters come from `Pix`, pictures of `kit/blocks` from
`PixArt`, a window from `PixPanel`, a program from `PixSlot`. Examples: `blockclock`, `blockhud`, `blockmusic`.

More for any of them: `Stats` (processor, memory, disk, network), `Levels` (the sound that plays), `Programs` (the user's),
`Cut` (a plate with cut corners), `Night` (its colours).

## Effects

Any widget on the desktop can wear one, chosen in "Edit desktop widgets": Glow, Old screen, Shine, Glitch. `"effect": "glow"`
in `widget.json` is the one it starts with. They are one shader, `kit/shaders/widget.frag`; the build line is in it.

## On the desktop

The anchor in the bar of a chosen widget fixes it to a corner, a side or the middle: it stays there when its size or the screen
changes, until it is dragged. "Add widgets" shows every one alive before it is put.

Right click on the desktop, "Edit desktop widgets" (or `ipc call widgets arrange`). Drag; the corner or the wheel changes
the size; the small bar changes the ground (Card, Glass, Clear). "Layouts" has whole desktops ready: they are the list
`all` in `engine/Layouts.js`, `[widget, size, x, y, ground, zoom]`; x and y up to 1 are a share of the room, above
that pixels, below 0 from the other side. With `stage` they are pixels of a screen of that size and grow with the real one;
`upright` is the list for an upright screen. A style names the one it begins with: `desktopWidgets` in the tokens of its profile,
or `firstWidgets` for one that only somebody new to Muda gets.

A film as wallpaper: put it in the folder of the wallpapers. It stops while windows cover it.

Which part of the wallpaper a screen shows: "Wallpaper" in "Edit desktop widgets", "Adjust" in Settings, or the call
`widgets adjustWallpaper`. Kept for each screen and picture (`shell/services/WallpaperFit.qml`), drawn by `FittedVisual.qml`.
Without a choice an upright screen shows what matters in the picture (`shell/services/wallpaperfocus.py`), any other the middle.

## `w`

|What|For|
|-|-|
|`w.size`, `w.small`, `w.large`|the size now|
|`w.settings`, `w.set(key, value)`|settings of this one widget|
|`w.store`, `w.save(object)`|data shared by all widgets of this kind, kept on disk; `save` replaces all of it|
|`w.live`|true while somebody can see it. **Every Timer: `running: root.w.live`**|
|`w.trial`|true in the gallery|
|`w.services`|the services of the shell: `system`, `media`, `audio`, `weather`, `files`, `near`, `care` ...|
|`w.look`|colours and measures: `fg`, `sub`, `accent`, `tile`, `line`, `dark`, `windows`, `nothing`|
|`w.twelve`, `w.clockText(date)`|12 hours, by the switch of this widget or by the clock of the person; the time in that way, without AM and PM|
|`w.tr(text)`, `w.locale`, `w.timeText(ms)`, `w.longDate(date)`, `w.age(ms)`|words, dates|
|`w.openLink(url)`, `w.openFile(path)`|opens it with the usual program|
|`w.ask([...], seconds, done)`|runs `widgets.py`; an answer younger than `seconds` is used again|

The first item may also have `heading` (another title), `ground` (two colours) and `ink` (writing on that ground).

## The kit

`Txt` (`strong`, `sub`), `Num`, `Glyph`, `Btn`, `Tile`, `Rows` (a list), `Field`, `Toggle`, `Tick`, `Slide`, `Meter`, `Ring`,
`Graph`, `Photo`, `Sky` (weather), `Empty` (nothing to show). Each is a short file in `modules/widgets/kit`.

A widget is a program: it runs with your rights. Only put folders there that you trust.
