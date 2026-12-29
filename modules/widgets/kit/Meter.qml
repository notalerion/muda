// SPDX-License-Identifier: GPL-3.0-or-later
// How full something is, 0 to 1
import QtQuick

Rectangle {
    id: root

    property real value: 0
    property color color2: Kit.look.accent

    implicitWidth: 100
    implicitHeight: 4
    radius: height / 2
    color: Kit.look.line

    Rectangle {
        height: parent.height
        width: Math.max(root.value > 0 ? height : 0, parent.width * Math.max(0, Math.min(1, root.value)))
        radius: height / 2
        color: root.color2

        Behavior on width {
            NumberAnimation {
                duration: Kit.look.moving
                easing.type: Easing.OutCubic
            }
        }
    }
}
