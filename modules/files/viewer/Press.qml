// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var look: null
    property var skin: ({})
    property string name: ""
    property int signSize: 12

    signal pressed

    width: 32
    height: 32
    radius: Math.min(16, skin.corner / 2)
    color: mouse.pressed ? look.pressed : mouse.containsMouse ? look.hover : "transparent"

    Sign {
        anchors.centerIn: parent
        signs: root.skin.signs
        name: root.name
        size: root.signSize
        color: root.look.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.pressed()
    }
}
