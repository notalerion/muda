// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Seg.qml
// A bar of n pieces, lit up to f (0 to 1); vertical: from below
import QtQuick

Grid {
    id: root

    property int n: 12
    property real f: 0
    property bool vertical: false
    property color on: Theme.fg
    property color off: Theme.s3
    readonly property int lit: Math.round(n * Math.max(0, Math.min(1, f)))
    readonly property real segW: vertical ? width : (width - (n - 1) * spacing) / Math.max(1, n)
    readonly property real segH: vertical ? (height - (n - 1) * spacing) / Math.max(1, n) : height

    columns: vertical ? 1 : n
    spacing: 4

    Repeater {
        model: root.n

        Rectangle {
            required property int index
            readonly property int k: root.vertical ? root.n - 1 - index : index
            width: root.segW
            height: root.segH
            radius: Math.min(width, height) / 2
            color: k < root.lit ? root.on : root.off
        }
    }
}
