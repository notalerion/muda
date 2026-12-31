// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property bool on: false
    signal toggled

    width: 40
    height: 20
    radius: 10
    color: on ? ui.accentColor : "transparent"
    border.color: on ? color : ui.dim

    Rectangle {
        x: root.on ? 24 : 4
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        radius: 6
        color: root.on ? root.ui.accentInk : root.ui.dim

        Behavior on x {
            NumberAnimation {
                duration: root.ui.time(120)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.toggled()
    }
}
