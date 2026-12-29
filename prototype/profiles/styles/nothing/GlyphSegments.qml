// SPDX-License-Identifier: GPL-3.0-or-later
// Segmented Glyph LED bar adapted from glyph-rice Seg.qml (GPL-3.0).
pragma ComponentBehavior: Bound

import QtQuick

Grid {
    id: root

    property int count: 10
    property real value: 0.0
    property bool vertical: false
    property real gap: 3
    property color onColor: "#f2f2f2"
    property color offColor: "#2a2a2a"

    readonly property int safeCount: Math.max(1, root.count)
    readonly property real clamped: Number.isFinite(root.value) ? Math.max(0, Math.min(1, root.value)) : 0
    readonly property int litCount: Math.round(root.safeCount * root.clamped)
    readonly property real segW: root.vertical
        ? Math.max(1, root.width)
        : Math.max(1, (root.width - (root.safeCount - 1) * root.spacing) / root.safeCount)
    readonly property real segH: root.vertical
        ? Math.max(1, (root.height - (root.safeCount - 1) * root.spacing) / root.safeCount)
        : Math.max(1, root.height)

    columns: root.vertical ? 1 : root.safeCount
    spacing: root.gap

    Repeater {
        model: root.safeCount

        Rectangle {
            required property int index

            readonly property int orderIndex: root.vertical ? (root.safeCount - 1 - index) : index

            width: root.segW
            height: root.segH
            radius: Math.min(width, height) / 2
            color: orderIndex < root.litCount ? root.onColor : root.offColor
        }
    }
}
