// SPDX-License-Identifier: GPL-3.0-or-later
// What a widget wears (shaders/widget.frag): "", "glow", "screen", "shine" or "glitch". The last two move for a second now and
// then, by a clock and not by an endless animation, so that nothing is drawn in between
import QtQuick

ShaderEffect {
    id: root

    property var source
    property string kind: ""
    property bool live: false
    property real calm: 1 // how fast the shell moves; 0: not at all
    property color shade: "#000000"
    property real shadow: 0.55
    property vector2d size: Qt.vector2d(1, 1)
    readonly property bool moves: (root.kind === "shine" || root.kind === "glitch") && root.calm > 0
    property real burst: 0
    property real glow: root.kind === "glow" || root.kind === "glitch" ? 0.75 : root.kind === "screen" ? 0.45 : 0
    property real lines: root.kind === "screen" ? 1 : 0
    property real shine: root.kind === "shine" ? root.burst : 0
    property real slip: root.kind === "glitch" && root.burst > 0 && root.burst < 1 ? Math.abs(Math.sin(root.burst * 9.4)) : 0
    property real seed: Math.floor(root.burst * 9) / 9

    fragmentShader: Qt.resolvedUrl("shaders/widget.frag.qsb")

    Timer {
        running: root.live && root.moves
        repeat: true
        interval: root.kind === "shine" ? 7000 : 9000
        onTriggered: once.restart()
    }
    NumberAnimation {
        id: once

        target: root
        property: "burst"
        from: 0
        to: 1
        duration: root.kind === "shine" ? 1100 : 450
        onStopped: root.burst = 0
    }
}
