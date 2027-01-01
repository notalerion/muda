// SPDX-License-Identifier: GPL-3.0-or-later
// A one-colour glyph in the colour of the text, as Windows has it in this window
import QtQuick
import QtQuick.Controls.impl

Item {
    id: root

    property string name: ""
    property int size: 16
    property color color: "white"
    property int code: Glyphs.codes[name] ?? 0
    property url picture: Qt.resolvedUrl(`icons/${root.name}.svg`)
    readonly property bool genuine: Glyphs.family !== "" && code > 0

    width: size
    height: size

    Text {
        anchors.centerIn: parent
        visible: root.genuine
        renderType: Text.NativeRendering
        color: root.color
        font.family: Glyphs.family
        font.pixelSize: root.size
        text: root.genuine ? String.fromCodePoint(root.code) : ""
    }

    IconImage {
        visible: !root.genuine && root.name !== ""
        anchors.fill: parent
        source: root.genuine || !root.name ? "" : root.picture
        sourceSize: Qt.size(root.size * Screen.devicePixelRatio, root.size * Screen.devicePixelRatio)
        color: root.color
    }
}
