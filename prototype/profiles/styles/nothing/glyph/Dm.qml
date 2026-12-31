// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Dm.qml
// A mask of dots: layer.enabled: true; layer.effect: Dm { step: 6 }
import QtQuick

ShaderEffect {
    property real step: 5
    readonly property real pitch: step
    property bool circle: false
    readonly property real circ: circle ? 1 : 0
    property real paper: 0
    readonly property size size: Qt.size(width, height)
    fragmentShader: Qt.resolvedUrl("shaders/dots.frag.qsb")
}
