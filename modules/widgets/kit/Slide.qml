// SPDX-License-Identifier: GPL-3.0-or-later
// A slider, 0 to 1
import QtQuick

Item {
    id: root

    property real value: 0

    signal moved(value: real)

    implicitWidth: 120
    implicitHeight: 20

    Meter {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        value: root.value
    }

    Rectangle {
        x: Math.max(0, Math.min(1, root.value)) * (parent.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: 14
        height: 14
        radius: 7
        color: Kit.look.accent
        border.width: Kit.look.windows ? 3 : 0
        border.color: Kit.look.hover
    }

    MouseArea {
        function at(x: real): void {
            root.moved(Math.max(0, Math.min(1, x / width)));
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: event => at(event.x)
        onPositionChanged: event => at(event.x)
        onWheel: event => root.moved(Math.max(0, Math.min(1, root.value + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
