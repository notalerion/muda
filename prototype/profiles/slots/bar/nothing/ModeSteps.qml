// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
// The power mode as steps that rise, lit up to the one in use
pragma ComponentBehavior: Bound

import QtQuick

Row {
    id: root

    required property int count
    required property int reached
    required property color on
    required property color off
    property int size: 3
    property int least: 5
    property int step: 3

    spacing: 2

    Repeater {
        model: root.count

        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: root.size
            height: root.least + index * root.step
            radius: width / 2
            color: index <= root.reached ? root.on : root.off
        }
    }
}
