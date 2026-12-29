// SPDX-License-Identifier: GPL-3.0-or-later
// A plate inside a widget. With `button` it can be pressed
import QtQuick

Rectangle {
    id: root

    property bool button: false
    property bool plain: false // no ground until the mouse is over it
    default property alias body: inside.data

    signal clicked()

    radius: Kit.look.tileRadius
    color: root.button && area.containsMouse ? Kit.look.hover : root.plain ? "transparent" : Kit.look.tile

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.button
        hoverEnabled: root.button
        onClicked: root.clicked()
    }

    Item {
        id: inside

        anchors.fill: parent
    }
}
