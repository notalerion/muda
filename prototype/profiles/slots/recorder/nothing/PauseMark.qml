// SPDX-License-Identifier: GPL-3.0-or-later
// Two bars, or a dot to go on
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property bool paused
    required property color ink

    implicitWidth: 16
    implicitHeight: 16

    Repeater {
        model: root.paused ? 1 : 2

        Rectangle {
            required property int index

            x: root.paused ? 2 : 2 + index * 8
            y: root.paused ? 2 : 1
            width: root.paused ? 12 : 4
            height: root.paused ? 12 : 14
            radius: width / 2
            color: root.ink
        }
    }
}
