// SPDX-License-Identifier: GPL-3.0-or-later
// Circular LED dot ring adapted from glyph-rice Ring.qml (GPL-3.0).
// Uses one scalar animation gated on visibility so hidden rings have zero wakeups.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property int count: 44
    property real value: 1.0
    property real dotSize: 6
    property color onColor: "#f2f2f2"
    property color offColor: "#2a2a2a"
    property bool animated: true

    readonly property int safeCount: Math.max(1, root.count)
    property real shown: Number.isFinite(root.value) ? Math.max(0, Math.min(1, root.value)) : 0

    Behavior on shown {
        enabled: root.visible && root.animated

        NumberAnimation {
            duration: Math.min(480, Math.max(140, root.safeCount * 8))
            easing.type: Easing.OutCubic
        }
    }

    Repeater {
        model: root.safeCount

        Rectangle {
            required property int index

            readonly property real angle: (index / root.safeCount) * 2 * Math.PI - Math.PI / 2
            readonly property real litAmount: Math.max(0, Math.min(1, root.shown * root.safeCount - index))
            readonly property real radiusPx: Math.max(0, (Math.min(root.width, root.height) - root.dotSize) / 2)

            x: root.width / 2 + Math.cos(angle) * radiusPx - width / 2
            y: root.height / 2 + Math.sin(angle) * radiusPx - height / 2
            width: root.dotSize
            height: root.dotSize
            radius: root.dotSize / 2
            color: litAmount <= 0
                ? root.offColor
                : (litAmount >= 1
                    ? root.onColor
                    : Qt.rgba(
                        root.offColor.r + (root.onColor.r - root.offColor.r) * litAmount,
                        root.offColor.g + (root.onColor.g - root.offColor.g) * litAmount,
                        root.offColor.b + (root.onColor.b - root.offColor.b) * litAmount,
                        root.offColor.a + (root.onColor.a - root.offColor.a) * litAmount
                    ))
        }
    }
}
