// SPDX-License-Identifier: GPL-3.0-or-later
// Brass, enamel and crystal, painted (shaders/hex-*.frag). Nothing glides: the light takes a small step twice a second while
// somebody looks, and now and then the lines are drawn anew, eight times in one second. All still when the shell does not move
import QtQuick

ShaderEffect {
    id: root

    required property var w
    property string kind: "clock"
    property bool still: false
    readonly property bool moves: root.w.live && !root.still && Number(root.w.services.system?.motionScale ?? 1) > 0
    property real time: 0.6
    property real drawing: 0
    property vector2d size: Qt.vector2d(root.width, root.height)
    property real hour: 0
    property real minute: 0
    property var digits
    property int more: 0 // drawings of this second still to come
    property int pace: 500 // from one small step to the next, in ms

    fragmentShader: Qt.resolvedUrl(`shaders/hex-${root.kind}.frag.qsb`)
    // Cache painted brass/crystal surfaces so sibling updates (bars, text, hover) never re-run 4x MSAA shaders at screen rate
    layer.enabled: root.visible && !root.still && root.width > 0 && root.height > 0
    layer.smooth: true
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(root.width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(root.height * (root.w.pixelScale || 1))))

    Timer {
        id: clock

        property int beat: 0

        running: root.moves
        repeat: true
        interval: root.more > 0 ? 125 : root.pace
        onTriggered: {
            if (root.more > 0) {
                root.more--;
                root.drawing = root.more % 3;
                return;
            }
            if (root.pace === 500)
                clock.interval = 500 - Date.now() % 500 + 8;
            root.time = (root.time + 0.024) % 12.5663706;
            beat = (beat + 1) % 16;
            if (beat === 0)
                root.more = 6;
        }
    }
}
