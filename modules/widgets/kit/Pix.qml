// SPDX-License-Identifier: GPL-3.0-or-later
// Writing in pixel art, for widgets with a "grid". A letter is 5 x 7 pixels of the drawing (`n` times that), and never blurred:
// it is written at the size of the screen and not scaled. y is the top of the capitals
import QtQuick

Item {
    id: root

    required property var w
    property string text: ""
    property int n: 1
    property color tone: "#ffffff"
    property bool shadow: true
    property bool outline: false
    property int room: 0 // no wider than this
    readonly property real unit: root.w.unit

    width: root.room > 0 ? Math.min(root.room, face.implicitWidth / root.unit) : face.implicitWidth / root.unit
    height: 7 * root.n

    component Line: Text {
        property int dx: 0
        property int dy: 0

        // The capitals stand on the base line, 7 pixels high
        x: dx * root.n
        y: (dy + 7) * root.n - Math.round(baselineOffset) / root.unit
        width: root.room > 0 ? root.room * root.unit : implicitWidth
        elide: root.room > 0 ? Text.ElideRight : Text.ElideNone
        transformOrigin: Item.TopLeft
        scale: 1 / root.unit
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        text: root.text
        color: "#000000"
        font.family: file.font.family
        font.pixelSize: Math.max(1, Math.round(9 * root.n * root.unit))
        font.hintingPreference: Font.PreferNoHinting
        font.features: ({ liga: 0, calt: 0 })
    }

    FontLoader {
        id: file

        source: Qt.resolvedUrl("fonts/Monocraft.ttf")
    }

    Repeater {
        model: root.outline ? [[-1, 0], [1, 0], [0, -1], [0, 1]] : root.shadow ? [[1, 1]] : []

        delegate: Line {
            required property var modelData

            dx: modelData[0]
            dy: modelData[1]
            color: root.outline ? "#000000" : Qt.rgba(root.tone.r / 4, root.tone.g / 4, root.tone.b / 4, root.tone.a * (root.n > 2 ? 0.6 : 1))
        }
    }
    Line {
        id: face

        color: root.tone
    }
}
