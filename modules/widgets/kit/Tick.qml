// SPDX-License-Identifier: GPL-3.0-or-later
// A round box to tick
import QtQuick

Rectangle {
    id: root

    property bool on: false

    signal clicked()

    implicitWidth: 18
    implicitHeight: 18
    radius: 9
    color: root.on ? Kit.look.accent : "transparent"
    border.width: root.on ? 0 : 1.5
    border.color: area.containsMouse ? Kit.look.accent : Kit.look.sub

    Glyph {
        anchors.centerIn: parent
        visible: root.on
        name: "check"
        size: 12
        color: Kit.look.accentInk
    }

    MouseArea {
        id: area

        anchors.fill: parent
        anchors.margins: -5
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
