// SPDX-License-Identifier: GPL-3.0-or-later
// Words on two strokes of a broad brush with a lit edge (shaders/alerion-stroke.frag). Long ones get smaller and take three lines
// New: Scrawl writes the words themselves with a brush; these stay plain letters, for whole sentences
import QtQuick

Item {
    id: root

    required property var w
    property string text: ""
    property color signal_: "#8a6bff"
    property real boil: 0
    property int px: 22
    property real room: root.height - 22

    FontLoader {
        id: letters

        source: Qt.resolvedUrl("fonts/Marcellus-Regular.ttf")
    }
    ShaderEffect {
        property real drawing: root.boil
        property color signal: root.signal_
        property vector2d size: Qt.vector2d(300, 74)

        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("shaders/alerion-stroke.frag.qsb")
        layer.enabled: visible && width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }
    Ink {
        x: root.width * 0.09
        y: (root.height - height) / 2 - 1
        width: root.width * 0.82
        height: root.room
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: root.px, letterSpacing: 0.6 })
        fontSizeMode: Text.Fit
        minimumPixelSize: 11
        wrapMode: Text.Wrap
        maximumLineCount: 3
        tone: "#fff4e4"
        style: Text.Raised
        styleColor: "#12081c"
        text: root.text
    }
}
