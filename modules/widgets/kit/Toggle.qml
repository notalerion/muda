// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property bool on: false

    signal clicked()

    implicitWidth: 36
    implicitHeight: 18
    radius: 9
    color: root.on ? Kit.look.accent : "transparent"
    border.width: root.on ? 0 : 1
    border.color: Kit.look.sub

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.on ? parent.width - width - 3 : 3
        width: 12
        height: 12
        radius: 6
        color: root.on ? Kit.look.accentInk : Kit.look.sub

        Behavior on x {
            NumberAnimation {
                duration: Kit.look.moving
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        onClicked: root.clicked()
    }
}
