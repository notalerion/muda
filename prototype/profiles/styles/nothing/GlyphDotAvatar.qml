// SPDX-License-Identifier: GPL-3.0-or-later
// Circular halftone dot-matrix badge for lock/user emblem (adapted from glyph-rice Art/Dm look, GPL-3.0).
// Pure QML without external binary shaders or home-path reads.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property color fgColor: "#f2f2f2"
    property color dimColor: "#2a2a2a"
    property color accentColor: root.fgColor
    property string initial: ""
    property bool activeAccent: false

    implicitWidth: 56
    implicitHeight: 56

    // 7x7 circular dot-matrix field
    Grid {
        anchors.centerIn: parent
        columns: 7
        spacing: Math.max(2, Math.round(Math.min(root.width, root.height) * 0.065))

        Repeater {
            model: 49

            Item {
                required property int index

                readonly property int gx: (index % 7) - 3
                readonly property int gy: Math.floor(index / 7) - 3
                readonly property int distSq: gx * gx + gy * gy
                readonly property bool insideCircle: distSq <= 10
                readonly property bool isCenter: distSq === 0
                readonly property bool isInnerRing: distSq >= 1 && distSq <= 4
                readonly property real cell: Math.max(3, Math.floor(Math.min(root.width, root.height) * 0.085))

                width: cell
                height: cell

                Rectangle {
                    anchors.centerIn: parent
                    visible: parent.insideCircle && !(parent.isCenter && root.initial.length > 0)
                    width: parent.isInnerRing ? parent.cell : Math.max(2, parent.cell - 1)
                    height: width
                    radius: width / 2
                    color: parent.isCenter && root.activeAccent
                        ? root.accentColor
                        : (parent.isInnerRing ? root.fgColor : root.dimColor)
                    opacity: parent.isInnerRing ? 0.55 : 0.35
                }
            }
        }
    }

    GlyphNum {
        anchors.centerIn: parent
        visible: root.initial.length > 0
        text: root.initial.slice(0, 1).toUpperCase()
        px: Math.max(18, Math.round(Math.min(root.width, root.height) * 0.48))
        color: root.activeAccent ? root.accentColor : root.fgColor
    }
}
