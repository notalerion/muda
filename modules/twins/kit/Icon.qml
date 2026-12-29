// SPDX-License-Identifier: GPL-3.0-or-later
// A one-colour glyph in the colour of the text, as Windows has it in this window
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string name: ""
    property int size: 16
    property color color: "white"
    readonly property bool genuine: Glyphs.family !== "" && name in Glyphs.codes

    width: size
    height: size

    Text {
        anchors.centerIn: parent
        visible: root.genuine
        renderType: Text.NativeRendering
        color: root.color
        font.family: Glyphs.family
        font.pixelSize: root.size
        text: root.genuine ? String.fromCodePoint(Glyphs.codes[root.name]) : ""
    }

    Image {
        id: picture

        anchors.fill: parent
        source: root.genuine || !root.name ? "" : Qt.resolvedUrl(`icons/${root.name}.svg`)
        sourceSize: Qt.size(root.size * Screen.devicePixelRatio, root.size * Screen.devicePixelRatio)
        visible: false
    }

    MultiEffect {
        visible: !root.genuine
        anchors.fill: picture
        source: picture
        brightness: 1
        colorization: 1
        colorizationColor: root.color
    }
}
