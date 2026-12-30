// SPDX-License-Identifier: GPL-3.0-or-later
// One-colour glyph: the owner's own Segoe Fluent Icons when `open` found it, else the free Fluent icon in icons/.
// Names that are not here come from modules/services/windows
import QtQuick
import QtQuick.Controls.impl
import "parts" as Parts

Item {
    id: root

    property var ui: null
    property string name: ""
    property int size: 16
    property color color: ui?.text ?? "white"
    readonly property var codes: ({
            "home": 0xe80f, "home-filled": 0xea8a, "talk": 0xe8bd, "create": 0xe790, "work": 0xe821, "code": 0xe943, "media": 0xe7f6, "tools": 0xe90f,
            "downloads": 0xe896, "library": 0xe8f1, "mine": 0xe71d, "popular": 0xe734, "popular-filled": 0xe735, "browsers": 0xe774, "chevron-left": 0xe76b, "folder": 0xe8b7, "network": 0xe774, "camera": 0xe722,
            "sound": 0xe767, "devices": 0xe88e, "screen": 0xe7f4, "system": 0xe770, "safe": 0xea18, "file": 0xe8a5, "info": 0xe946, "program": 0xe71d
        })
    readonly property var own: ["home", "home-filled", "talk", "talk-filled", "create", "create-filled", "work", "work-filled", "code", "code-filled", "media", "media-filled",
        "tools", "tools-filled", "downloads", "downloads-filled", "library", "library-filled", "mine", "mine-filled", "program", "program-filled", "verified-filled", "popular", "popular-filled", "browsers", "browsers-filled", "chevron-left",
        "folder", "network", "camera", "sound", "devices", "screen", "system", "safe", "file", "info"]
    readonly property bool mine: own.includes(name)
    readonly property bool genuine: mine && (ui?.iconFont ?? "") !== "" && codes[name] !== undefined

    width: size
    height: size

    Text {
        anchors.centerIn: parent
        visible: root.genuine
        renderType: Text.NativeRendering
        color: root.color
        font.family: root.ui?.iconFont ?? ""
        font.pixelSize: root.size
        text: root.genuine ? String.fromCodePoint(root.codes[root.name]) : ""
    }

    IconImage {
        visible: root.mine && !root.genuine
        anchors.fill: parent
        source: root.mine && !root.genuine ? Qt.resolvedUrl(`icons/${root.name}.svg`) : ""
        sourceSize: Qt.size(root.size * Screen.devicePixelRatio, root.size * Screen.devicePixelRatio)
        color: root.color
    }

    Parts.Glyph {
        visible: !root.mine
        ui: root.ui
        size: root.size
        name: root.mine ? "" : root.name
        color: root.color
    }
}
