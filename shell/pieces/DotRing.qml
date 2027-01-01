// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Ring.qml
// A ring of n dots, lit clockwise from 12 up to f (0 to 1)
import QtQuick

Item {
    id: root

    property int n: 44
    property real f: 1
    property real dot: 6
    required property color on
    required property color off
    property bool animate: true
    required property bool moving
    property real shown: Number.isFinite(f) ? Math.max(0, Math.min(1, f)) : 0
    Behavior on shown {
        enabled: root.visible && root.animate && root.moving
        NumberAnimation { duration: Math.min(480, Math.max(140, root.n * 8)); easing.type: Easing.OutCubic }
    }

    Repeater {
        model: root.n

        Rectangle {
            required property int index
            readonly property real a: index / root.n * 2 * Math.PI - Math.PI / 2
            readonly property real k: Math.max(0, Math.min(1, root.shown * root.n - index))
            x: root.width / 2 * (1 + Math.cos(a)) - width / 2
            y: root.height / 2 * (1 + Math.sin(a)) - height / 2
            width: root.dot
            height: root.dot
            radius: root.dot / 2
            color: k <= 0 ? root.off : k >= 1 ? root.on
                : Qt.rgba(root.off.r + (root.on.r - root.off.r) * k,
                          root.off.g + (root.on.g - root.off.g) * k,
                          root.off.b + (root.on.b - root.off.b) * k,
                          root.off.a + (root.on.a - root.off.a) * k)
        }
    }
}
