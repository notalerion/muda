// SPDX-License-Identifier: GPL-3.0-or-later
// The keys that move the pointer (services.access.pointerKeys), drawn as they lie on the keyboard.
// Every style gives it its corners, colours and font. From: FilterTiles.qml
import QtQuick

Grid {
    id: root

    required property var pointerKeys
    property real radius: 6
    property color fg: "white"
    property color line: "#40808080"
    property color tile: "transparent"
    property string face: ""
    readonly property real side: Math.min(120, (root.width - root.spacing * (root.columns - 1)) / root.columns)

    columns: 3
    spacing: 6

    Repeater {
        model: root.pointerKeys.keys

        Rectangle {
            id: key

            required property var modelData

            width: root.side
            height: words.height + 14
            radius: root.radius
            color: root.tile
            border.width: 1
            border.color: root.line

            Accessible.role: Accessible.StaticText
            Accessible.name: `${key.modelData[0]}: ${key.modelData[1]}`

            Column {
                id: words

                anchors.centerIn: parent
                width: parent.width - 12

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: key.modelData[0]
                    color: root.fg
                    font.family: root.face
                    font.pixelSize: 15
                    font.bold: true
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: key.modelData[1]
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: root.fg
                    font.family: root.face
                    font.pixelSize: 12
                }
            }
        }
    }
}
