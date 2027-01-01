// SPDX-License-Identifier: GPL-3.0-or-later
// A slider, 0 to `to`
import QtQuick
import qs.pieces

Item {
    id: root

    property real value: 0
    property real to: 1
    readonly property real mark: 1 / root.to

    signal moved(value: real)

    implicitWidth: 120
    implicitHeight: 20

    Meter {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        value: root.value / root.to
    }

    Rectangle {
        visible: root.mark < 1
        anchors.verticalCenter: parent.verticalCenter
        x: root.mark * parent.width - width / 2
        width: 2
        height: 12
        radius: 1
        color: Kit.look.accent
    }

    Rectangle {
        x: Math.max(0, Math.min(1, root.value / root.to)) * (parent.width - width)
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
            root.moved(Loud.held(Math.max(0, Math.min(1, x / width)), root.mark) * root.to);
        }

        anchors.fill: parent
        preventStealing: true
        onPressed: event => at(event.x)
        onPositionChanged: event => at(event.x)
        onWheel: event => root.moved(Math.max(0, Math.min(root.to, root.value + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
