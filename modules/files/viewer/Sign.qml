// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit" as Kit

Item {
    id: root

    property string signs: "fluent"
    property string name: ""
    property int size: 16
    property color color: "white"
    readonly property var symbols: ({ "caption-close": "close", "play": "play_arrow", "pause": "pause", "music": "music_note" })

    width: size
    height: size

    Kit.Icon {
        visible: root.signs === "fluent"
        name: root.name
        size: root.size
        color: root.color
    }

    Text {
        anchors.centerIn: parent
        visible: root.signs === "symbols"
        text: root.symbols[root.name] ?? ""
        color: root.color
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.size * 1.4
    }
}
