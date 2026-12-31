# Make your own style

A style is how Muda looks: the bar, the start menu, the lock screen, the colours, the sounds. The work behind it (network,
sound, windows, passwords, updates) is done by Muda itself and is the same for every style. So you draw, and nothing breaks:
a part you do not make comes from the style yours is made from.

This page builds a small style called `minimal`, one file at a time. All its files are in `examples/style-minimal`, made
by following this page; `cp -r examples/style-minimal/*/ .` puts them all in their places in the code. You need a text editor and a terminal. You do not need to know QML, the language the parts are
written in: copy the examples and change them.

**Contents:** [Ten minutes](#a-style-in-ten-minutes) · [The layers](#the-layers) · [Where files go](#where-the-files-go) ·
[Bar](#the-bar) · [Launcher](#the-launcher) · [Notifications](#notifications) · [Lock screen](#the-lock-screen) ·
[Settings](#the-settings-app) · [Windows](#windows) · [Terminal](#the-terminal) · [Wallpaper](#wallpaper) ·
[Sounds](#sounds) · [Pointer](#pointer) · [Trouble](#when-something-is-wrong)

## A style in ten minutes

**1. Make one file.** Its name is the name of the style: small letters, digits, `-` and `_`.

`~/.config/muda/profiles/minimal.json`

```json
{
  "name": "minimal",
  "extends": "nothing",
  "mode": "dark",
  "tokens": {
    "bg": "#14201d",
    "surface": "#1d2c28",
    "raised": "#273a35",
    "border": "#3a514a",
    "quiet": "#5f736c",
    "muted": "#9db0a9",
    "fg": "#eef3ef",
    "accent": "#f2b84b"
  }
}
```

**2. Switch to it.** Open Settings > Styles (in the style `windows`: Settings > Personalization > Themes) and choose
`minimal`. It is in the list as soon as the file is saved. Or in a terminal:

```sh
call() { qs ipc --pid "$(cat "$XDG_RUNTIME_DIR/muda-shell.up")" call "$@"; }
call profile switchTo minimal
```

That is a whole style: bar, menus, Settings and lock screen, in your colours.

**3. Change a colour, save, and switch again** with the same command. To go back: `call profile switchTo default`.

|Colour|For|
|-|-|
|`bg`, `surface`, `raised`|the ground, a panel on it, a button on the panel|
|`border`, `quiet`|lines, and what is hardly there|
|`fg`, `muted`|words, and less important words|
|`accent`|the one colour that stands out|

`extends` names the style yours is made from:

|`extends`|What you get|
|-|-|
|`nothing`|every part. It takes all eight colours|
|`windows`|every part. It takes `accent` and `fontFamily`; its greys stay|
|`default`|only a plain bar, launcher, power menu, lock screen and wallpaper picker. For somebody who draws all the rest|

The eight colours are for one mode, the one in `mode`. In the other mode the parts of `nothing` use their own greys.

## The layers

```
  style      what you see          profile file, parts, colours, sounds        yours
  ────────────────────────────────────────────────────────────────────────────────────
  slots      the places            bar, launcher, lock, ... one part in each   fixed names
  ────────────────────────────────────────────────────────────────────────────────────
  engine     what really happens   services: network, audio, apps, wm, ...     never yours
```

A part gets four things from the engine, and needs nothing else:

|It gets|What it is|Example|
|-|-|-|
|`tokens`|the values of your profile file|`root.tokens.accent`|
|`services`|what is true now, and what can be done|`root.services.audio.volume`, `root.services.audio.setVolume(0.5)`|
|`bus`|opens and closes the other parts|`root.bus.toggle("launcher", root.screen.name)`|
|`screen`|the screen it is on|`root.screen.name`|

|A style may|A style must not|Because|
|-|-|-|
|read `services` and call their functions|start programs|the engine does it once for all, and cleans up|
|draw what it likes, in its own folder, and take `import qs.pieces`|read or write files|a choice is kept by the service it belongs to|
|open other parts through `bus`|load a part or a file of another style|that style can be changed or taken away|
|leave parts out|ask which style is on|put a value in the profile file and read it from `tokens`|
|draw the field for a password|check, keep or print a password|`services.session` and `services.polkit` do that|

All slots and services: [SLOTS.md](SLOTS.md).

## Where the files go

|Place|What works there|Good for|
|-|-|-|
|`~/.config/muda/`: `profiles/`, `slots/`, `styles/`|colours, parts of the screen, the Settings app|your own computer. An update never touches it|
|A copy of the code (`git clone`, see [README](../README.md#install-the-desktop-only))|everything on this page|a whole style, and one that you share|

From here on the paths are those of the code. For your own folder take away `prototype/profiles/`: the part
`prototype/profiles/slots/bar/minimal/Surface.qml` is then `~/.config/muda/slots/bar/minimal/Surface.qml`. Windows,
terminal, wallpaper and the files of a sound set are found only in the code.

Work in one of the two places: a profile file in your own folder wins over the one with the same name in the code. So move
the file of the first chapter to `prototype/profiles/profiles/minimal.json` now.

To see what you changed in the code:

```sh
tools/live/put              # copies your changed files into the installed Muda
muda shell restart
```

`tools/live/put` is for a Muda that you installed from the code yourself. After an update run it again. On a computer that was
installed from the USB stick Muda belongs to the system: there, use your own folder.

A change in the profile file needs only `switchTo` again. A change in a `.qml` file needs `muda shell restart`.

## A part of the screen

Every part is one folder, `slots/SLOT/STYLE/`, with a file `Surface.qml`. Make one that already works:

```sh
bash prototype/profiles/new-part.sh bar minimal
```

Then name it in your profile file. This is the one of the finished example, with all that comes below; write down only the
parts you have made, because a part that is named and not there keeps the style from loading:

`prototype/profiles/profiles/minimal.json`

```json
{
  "name": "minimal",
  "extends": "nothing",
  "mode": "dark",
  "tokens": {
    "bg": "#14201d",
    "surface": "#1d2c28",
    "raised": "#273a35",
    "border": "#3a514a",
    "quiet": "#5f736c",
    "muted": "#9db0a9",
    "fg": "#eef3ef",
    "accent": "#f2b84b",
    "fontFamily": "Rubik",
    "sounds": ["minimal", "muda-soft"],
    "pointer": ["Bibata-Modern-Amber", "Muda-Fluent"]
  },
  "slots": {
    "bar": { "impl": "minimal", "tokens": { "thickness": 40 } },
    "launcher": { "impl": "minimal", "tokens": { "width": 520, "radius": 16 } },
    "notifications": { "impl": "minimal", "tokens": { "radius": 16 } },
    "lock": { "impl": "minimal" }
  }
}
```

`impl` is the folder of the part. `tokens` inside a slot are only for that part. With a new `impl` the slot tokens of the
style you extend are not taken over: write down what your part reads.

**What your parts share** goes into `styles/STYLE/`. Here it is one button:

`prototype/profiles/styles/minimal/Key.qml`

```qml
import QtQuick

Rectangle {
    id: root

    required property var tokens
    property string text: ""
    property bool chosen: false

    signal pressed

    implicitWidth: label.implicitWidth + 24
    implicitHeight: 28
    radius: height / 2
    color: root.chosen ? root.tokens.accent : area.pressed ? root.tokens.border : area.containsMouse ? root.tokens.raised : "transparent"

    Text {
        id: label

        anchors.centerIn: parent
        text: root.text
        textFormat: Text.PlainText
        color: root.chosen ? root.tokens.bg : root.tokens.fg
        font.family: root.tokens.fontFamily
        font.pixelSize: 14
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.pressed()
    }
}
```

Each file in that folder has a line in a list, `NAME 1.0 FILE`:

`prototype/profiles/styles/minimal/qmldir`

```
Key 1.0 Key.qml
```

A part takes it in with `import "../../../styles/minimal"`.

## The bar

`prototype/profiles/slots/bar/minimal/Surface.qml`

```qml
// From: prototype/profiles/new-part.sh bar minimal, then filled in
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/minimal"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int thickness: root.tokens.thickness ?? 40
    readonly property int reportedExclusiveZone: root.committed ? root.thickness : 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    visible: root.committed
    color: root.tokens.bg
    implicitHeight: root.thickness
    anchors { top: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-bar-minimal"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Row {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4

        Key {
            tokens: root.tokens
            text: root.services.i18n.tr("Apps")
            onPressed: root.bus.toggle("launcher", root.screenName)
        }

        Repeater {
            model: root.services.wm.desktopsFor(root.screenName)

            Key {
                required property var modelData

                tokens: root.tokens
                text: modelData.name || modelData.number
                chosen: modelData.id === root.services.wm.activeWorkspaceFor(root.screenName)
                onPressed: root.services.wm.focusWorkspace(modelData.id, root.screenName)
            }
        }
    }

    Key {
        anchors.centerIn: parent
        tokens: root.tokens
        text: root.services.clock.timeText
        onPressed: root.bus.toggle("notifications", root.screenName)
    }

    Row {
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4

        Key {
            tokens: root.tokens
            text: `${root.services.i18n.tr("Volume")} ${Math.round(root.services.audio.volume * 100)} %`
            onPressed: root.bus.toggle("quickSettings", root.screenName)
        }

        Key {
            visible: root.services.power.hasBattery
            tokens: root.tokens
            text: `${root.services.i18n.tr("Battery")} ${root.services.power.batteryPercent} %`
            onPressed: root.bus.toggle("quickSettings", root.screenName)
        }

        Key {
            tokens: root.tokens
            text: root.services.i18n.tr("Power")
            onPressed: root.bus.toggle("power", root.screenName)
        }
    }
}
```

The first lines, down to `committed`, are in every part. `exclusiveZone` is the room that windows leave free for the bar.
Words go through `services.i18n.tr`, then they appear in the language of the computer where Muda has a translation.

**Left out:** the bar of the style you extend.

## The launcher

`prototype/profiles/slots/launcher/minimal/Surface.qml`

```qml
// From: prototype/profiles/new-part.sh launcher minimal, then filled in
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    function close(): void {
        root.bus.close("launcher", root.screenName);
    }

    function start(program: var): void {
        if (!program)
            return;
        root.close();
        root.services.apps.launch(program.id);
    }

    visible: root.committed && root.open
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-launcher-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        search.text = "";
        if (root.visible)
            search.forceActiveFocus();
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "launcher" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(root.tokens.width ?? 520, root.width - 32)
        height: Math.min(480, root.height - 96)
        radius: root.tokens.radius ?? 16
        color: root.tokens.surface
        border { width: 1; color: root.tokens.border }

        MouseArea {
            anchors.fill: parent
        }

        TextInput {
            id: search

            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 20 }
            color: root.tokens.fg
            selectionColor: root.tokens.accent
            selectedTextColor: root.tokens.bg
            font.family: root.tokens.fontFamily
            font.pixelSize: 20
            clip: true

            onTextChanged: list.currentIndex = 0
            Keys.onEscapePressed: root.close()
            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onReturnPressed: root.start(list.model[list.currentIndex])
            Keys.onEnterPressed: root.start(list.model[list.currentIndex])

            Text {
                visible: search.text === ""
                text: root.services.i18n.tr("Search")
                color: root.tokens.muted
                font: search.font
            }
        }

        ListView {
            id: list

            anchors { top: search.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
            clip: true
            model: root.visible ? root.services.apps.search(search.text) : []

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: list.width
                height: 44
                radius: 10
                color: ListView.isCurrentItem ? root.tokens.raised : "transparent"

                Image {
                    id: icon

                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 28
                    height: 28
                    sourceSize { width: 56; height: 56 }
                    source: row.modelData.iconPath
                }

                Text {
                    anchors { left: icon.right; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.tokens.fg
                    font.family: root.tokens.fontFamily
                    font.pixelSize: 15
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: list.currentIndex = row.index
                    onClicked: root.start(row.modelData)
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: root.services.i18n.tr("Nothing found")
                color: root.tokens.muted
                font.family: root.tokens.fontFamily
                font.pixelSize: 15
            }
        }
    }
}
```

`onSlotOpenChanged` is how a part hears that it is to open or close, from a key, the bar or another part. Quick settings,
the power menu and the other panels work the same way, each with its own slot name.

**Left out:** the launcher of the style you extend.

## Notifications

One part does both: what pops up, and the list that the clock opens.

`prototype/profiles/slots/notifications/minimal/Surface.qml`

```qml
// From: prototype/profiles/new-part.sh notifications minimal, then filled in
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/minimal"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool mine: root.services.wm.focusedMonitor === root.screenName
    readonly property var shown: root.open ? root.services.notifications.list : root.mine ? root.services.notifications.popups : []

    function close(): void {
        root.bus.close("notifications", root.screenName);
    }

    visible: root.committed && (root.open || root.shown.length > 0)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region { item: root.open ? everywhere : list }

    WlrLayershell.namespace: "muda-proto-notifications-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "notifications" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }
    }

    MouseArea {
        id: everywhere

        anchors.fill: parent
        enabled: root.open
        focus: root.open
        Keys.onEscapePressed: root.close()
        onClicked: root.close()
    }

    ListView {
        id: list

        anchors { top: parent.top; right: parent.right; margins: 12 }
        width: Math.min(360, root.width - 24)
        height: Math.min(contentHeight, root.height - 24)
        spacing: 8
        clip: true
        model: root.shown

        header: Item {
            width: list.width
            height: root.open ? 40 : 0
            visible: root.open

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.services.i18n.tr(list.count > 0 ? "Notifications" : "No notifications")
                color: root.tokens.fg
                font.family: root.tokens.fontFamily
                font.pixelSize: 15
            }

            Key {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: list.count > 0
                tokens: root.tokens
                text: root.services.i18n.tr("Clear all")
                onPressed: root.services.notifications.clearAll()
            }
        }

        delegate: Rectangle {
            id: card

            required property var modelData

            width: list.width
            height: words.implicitHeight + 28
            radius: root.tokens.radius ?? 16
            color: root.tokens.surface
            border { width: 1; color: root.tokens.border }

            MouseArea {
                anchors.fill: parent
                onClicked: root.services.notifications.invokeAction(card.modelData.id, "default")
            }

            Column {
                id: words

                anchors { left: parent.left; right: gone.left; top: parent.top; margins: 14 }
                spacing: 4

                Text {
                    width: parent.width
                    text: card.modelData.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.tokens.fg
                    font { family: root.tokens.fontFamily; pixelSize: 15; bold: true }
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: card.modelData.words
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: root.tokens.muted
                    font { family: root.tokens.fontFamily; pixelSize: 14 }
                }
            }

            Key {
                id: gone

                anchors { right: parent.right; top: parent.top; margins: 8 }
                tokens: root.tokens
                text: "×"
                onPressed: root.open ? root.services.notifications.dismiss(card.modelData.id) : root.services.notifications.dismissPopup(card.modelData.id)
            }
        }
    }
}
```

`Text.PlainText` matters here: the words come from other programs, and without it they could bring pictures and links along.

**Left out:** the notifications of the style you extend. With `extends: "default"`, a plain box of Muda, so that none is lost.

## The lock screen

`prototype/profiles/slots/lock/minimal/Surface.qml`

```qml
import QtQuick
import Quickshell

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    onCommittedChanged: {
        if (root.committed)
            password.forceActiveFocus();
    }
    Component.onCompleted: {
        if (root.committed)
            password.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: root.tokens.bg
    }

    Column {
        anchors.centerIn: parent
        spacing: 24

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.services.clock.timeText
            color: root.tokens.fg
            font { family: root.tokens.fontFamily; pixelSize: 96 }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 300
            height: 48
            radius: 24
            color: root.tokens.surface
            border { width: 2; color: password.activeFocus ? root.tokens.accent : root.tokens.border }

            TextInput {
                id: password

                anchors { left: parent.left; right: parent.right; margins: 20; verticalCenter: parent.verticalCenter }
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                readOnly: root.services.session.busy
                color: root.tokens.fg
                font.pixelSize: 18
                clip: true

                onAccepted: {
                    root.services.session.authenticate(password.text);
                    password.clear();
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.services.session.busy ? root.services.i18n.tr("Checking...") : root.services.session.error || root.services.i18n.tr("Enter your password")
            textFormat: Text.PlainText
            color: root.tokens.muted
            font { family: root.tokens.fontFamily; pixelSize: 15 }
        }
    }
}
```

This part is no window, only a drawing: the lock itself and the password stay with the engine. If yours does not load, a
plain one of Muda comes. If it loads and does not work, `Ctrl+Shift+Escape` brings the plain one while the screen is locked.
Try that key once before you rely on a lock screen of your own.

**Left out:** the lock screen of the style you extend.

## The Settings app

With `extends: "nothing"` there is nothing to do: Settings takes your eight colours. The example leaves it at that. This
chapter is for somebody who wants other shapes.

The pages belong to the engine. A style gives them their look with a kit, a folder `prototype/profiles/styles/minimal/settings`
with three files or more. The smallest kit is a list of colours, `Kit.qml`:

```qml
import QtQuick

QtObject {
    id: root

    property var tokens: ({})

    readonly property color bg: root.tokens.bg
    readonly property color fg: root.tokens.fg
    readonly property color subfg: root.tokens.muted
    readonly property color sectionColor: root.tokens.muted
    readonly property color accent: root.tokens.accent
    readonly property color accentFg: root.tokens.bg
    readonly property color cardColor: root.tokens.surface
    readonly property color cardHover: root.tokens.raised
    readonly property color cardBorderColor: root.tokens.border
    readonly property color inputBg: root.tokens.raised
    readonly property string fontFamily: root.tokens.fontFamily
    readonly property int cardRadius: 16
    readonly property int groupedRadius: 6
    readonly property int cardBorderWidth: 1

    readonly property var controls: ({
        SectionHeader: Qt.resolvedUrl("SectionHeader.qml")
    })
}
```

`controls` lists the pieces you draw yourself. This one draws the headings, `SectionHeader.qml`:

```qml
import QtQuick

Text {
    property var control
    property var kit
    property var tokens
    property var strings

    text: control?.text ?? ""
    color: kit?.accent ?? "transparent"
    font { family: kit?.fontFamily ?? ""; pixelSize: 15; bold: true }
}
```

And the list of the files, `qmldir`:

```
Kit 1.0 Kit.qml
SectionHeader 1.0 SectionHeader.qml
```

A piece that you do not draw looks as in Caelestia, in Caelestia's own colours. So this small kit runs, but the window is half
yours and half grey until you have drawn `WindowFrame`, `NavPane`, `PageBase` and the rows too. All pieces, and what each one
gets: [SETTINGS.md](SETTINGS.md). A finished set to learn from is `prototype/profiles/styles/nothing/settings`.

**Left out** (no `Kit.qml`): the Settings of the style you extend. With `extends: "default"`, those of Caelestia.

## Windows

Borders, corners and gaps of all windows. The language is Lua:

`hypr/profiles/minimal.lua`

```lua
local function paint(ctx)
    ctx.set_config({ general = { col = {
        active_border   = "rgb(" .. ctx.look.accent:sub(2) .. ")",
        inactive_border = "rgb(3a514a)",
    } } })
end

return {
    config = {
        general    = { border_size = 2, gaps_in = 5, gaps_out = 10 },
        decoration = { rounding = 12 },
    },
    apply   = paint,
    restyle = paint,
}
```

`config` takes the [settings of Hyprland](https://wiki.hypr.land/Configuring/Variables/). `apply` runs when the
style comes, `restyle` when the user changes the accent or the mode; `ctx.look` has `accent` and `mode`. All of it is put back when another style comes. Title bars,
animations and rules: read `hypr/profiles/nothing.lua`.

**Left out:** the windows of the style you extend. With a file of your own, nothing of that style's file is used, the title bar
included.

## The terminal

Three files, each on its own. The colours, for kitty:

`modules/terminal/kitty/themes/minimal.conf`

```conf
foreground            #eef3ef
background            #14201d
selection_foreground  #14201d
selection_background  #f2b84b
cursor                #f2b84b
cursor_text_color     #14201d

color0   #273a35
color8   #5f736c
color1   #e8806a
color9   #f09a87
color2   #8fc48a
color10  #a9d6a4
color3   #f2b84b
color11  #f7cd7d
color4   #7fb3c8
color12  #9cc8d9
color5   #c59bc4
color13  #d6b4d5
color6   #7cc4b0
color14  #9bd6c5
color7   #d3ddd7
color15  #eef3ef
```

A second file, `minimal-light.conf`, is for the light mode.

The line you type in, for zsh. It needs one function that sets `PROMPT`:

`modules/shell-prompt/zsh/prompts/minimal.zsh`

```zsh
_muda_prompt_render() {
    local mark="%F{yellow}"
    (( _MUDA_LAST_STATUS == 0 )) || mark="%F{red}"

    psvar=("$_MUDA_GIT_BRANCH")
    PROMPT="%~%F{8}${_MUDA_GIT_BRANCH:+ %1v}%f ${mark}>%f "
    RPROMPT=""
}
```

What a new terminal shows: a [fastfetch](https://github.com/fastfetch-cli/fastfetch/wiki/Configuration) file and a picture
made of letters. `$1` in the picture is the first colour of the list:

`modules/fetch/configs/minimal.json`

```json
{
  "logo": {
    "type": "file",
    "source": "__LOGO_DIR__/minimal.txt",
    "color": { "1": "#f2b84b", "2": "#7cc4b0" },
    "padding": { "left": 2, "right": 4 }
  },
  "display": { "separator": "  " },
  "modules": [
    { "id": "cpu", "type": "cpu", "key": "CPU" },
    { "id": "memory", "type": "memory", "key": "Memory" },
    { "id": "disk", "type": "disk", "key": "Disk", "folders": "/" },
    { "id": "uptime", "type": "uptime", "key": "Uptime" }
  ]
}
```

`modules/fetch/logos/minimal.txt`

```
$1  _ __ ___
$1 | '_ ` _ \
$1 | | | | | |
$2 |_| |_| |_|
```

**Left out:** the file of `default`, for each of the three, whatever style you extend.

## Wallpaper

Two pictures for each mode, named after the style. Muda shows them until the user chooses another one. With a photo of
yours, or, as here, a plain run of colour:

```sh
cd shell/assets/wallpapers
magick -size 2560x1440 gradient:'#2f5247-#0d1613' -quality 85 minimal-dark-landscape.webp
magick -size 1440x2560 gradient:'#2f5247-#0d1613' -quality 85 minimal-dark-portrait.webp
```

The names are `STYLE-MODE-landscape.webp` and `STYLE-MODE-portrait.webp`, the mode is `dark` or `light`, and `portrait` is for
a screen that stands upright.

**Left out:** the general wallpaper of Muda, not that of the style you extend.

## Sounds

`"sounds"` in the profile file is a list of sound sets. For each event the first set that has a sound for it is used. Muda
brings `muda-soft` and `muda-dots`; the sets of the system (`ocean`, `freedesktop`) work too.

A set of your own is a folder with this file, and the sounds beside it in `stereo/`:

`shell/assets/sounds/minimal/index.theme`

```ini
[Sound Theme]
Name=Minimal
Comment=Own sounds, the rest from Muda Soft
Inherits=muda-soft
Directories=stereo

[stereo]
OutputProfile=stereo
```

The files are called `message-new-instant.oga`, `desktop-login.oga`, `power-plug.oga`, `power-unplug.oga`, `device-added.oga`,
`device-removed.oga`, `battery-low.oga` and `screen-capture.oga`. The example has none of its own, so all come from `muda-soft`.

A set can also lie in `~/.local/share/sounds/NAME/`. That needs no copy of the code.

**Left out:** the sounds of the style you extend.

## Pointer

`"pointer"` in the profile file is a list of pointers. The first one that is there is used:

    "pointer": ["Bibata-Modern-Amber", "Muda-Fluent"]

Muda brings `Muda-Fluent` and `Muda-Dots` along. It fetches `Bibata-Modern-Ice`, `-Classic` and `-Amber` and `Bibata-Original-Ice`
and `-Classic` from the internet when they are missing. Every other pointer theme works by the name of its folder in
`~/.local/share/icons` or `/usr/share/icons`. What the user chooses in Settings wins.

**Left out:** the pointer of the style you extend.

## The rest

|What|Where|Left out|
|-|-|-|
|Windows of Muda's own programs: Store, services, widgets|`look` in the profile file, see [THEMES.md](THEMES.md#the-look-of-programs-the-key-look)|that of the style you extend|
|Icons, letters and colours of other programs|`themes/profiles/STYLE.json`, see [themes/README.md](../themes/README.md)|that of the style you extend|
|Names and icons of single programs|`modules/apps/styles/STYLE.json`|that of the style you extend|
|A widget|[WIDGETS.md](WIDGETS.md)|widgets work in every style|

## When something is wrong

A style that does not load is refused, and the one before stays. The answer of `switchTo` names the file and the line:

```sh
call profile switchTo minimal
call profile status | jq '{state, lastError}'
bash prototype/profiles/check.sh 2>&1 | grep minimal     # in the code; takes a minute or two
```

The last line lists what is wrong with your files. A line with `"name" not found on type "QuickshellScreenInfo"` is no fault, the
shipped parts have it too.

|What you see|What it is|
|-|-|
|`there is no part bar/minimal`|the profile file names a part whose folder or `Surface.qml` is not there|
|`did not map within 2000 ms`|a part with `mustMap: true` never became visible. `visible` must follow `committed`|
|`... is not a type`|a file is missing in `qmldir`, or the `import` line is|
|A change is not seen|`.qml` files need `muda shell restart`. A file in `~/.config/muda` wins over the one in the code|
|No desktop at all|`Super+Shift+Escape` starts Muda with less, then switch to `default`|

Before you give it to somebody: look at it on an upright screen, switch to `default` and back twice, and pass on only pictures,
letters and sounds whose licence allows it.
