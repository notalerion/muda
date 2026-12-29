// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string iconName: ""
    property string text: ""
    signal clicked

    width: label.implicitWidth + 48
    height: 32
    radius: 4
    color: !enabled || !mouse.containsMouse ? "transparent" : mouse.pressed ? ui.pressed : ui.hover

    Icon {
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        size: 16
        name: root.iconName
        color: label.color
    }

    Words {
        id: label

        x: 36
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        text: root.text
        color: root.enabled ? root.ui.text : root.ui.off
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
