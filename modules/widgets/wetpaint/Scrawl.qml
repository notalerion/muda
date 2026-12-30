// SPDX-License-Identifier: GPL-3.0-or-later
// Words written by hand with a wet brush, on a dark coat that keeps them readable on any ground (shaders/paint-tag.frag)
import QtQuick
import "../kit"

Ink {
    id: root

    property real boil: 0

    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/SedgwickAveDisplay-Regular.ttf")
    }

    height: Math.ceil(root.px * 1.3) + 6
    leftPadding: 6
    rightPadding: 6
    verticalAlignment: Text.AlignVCenter
    font: ({ family: letters.font.family, pixelSize: root.px, letterSpacing: 1 })
    layer.enabled: true
    layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
    layer.smooth: true
    layer.effect: ShaderEffect {
        property real boil: root.boil
        property real fat: 0
        property real run: 0
        property real neon: 0
        property real seed: 1
        property color coat: "#130d1c"
        property color main_: root.color
        property vector2d size: Qt.vector2d(root.width, root.height)

        fragmentShader: Qt.resolvedUrl("shaders/paint-tag.frag.qsb")
    }
}
