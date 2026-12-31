// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: push

    property string text: ""
    property bool main: false
    property bool usable: true
    property int least: 96
    property int room: 32

    signal clicked()

    implicitWidth: Math.max(push.least, label.implicitWidth + push.room)
    implicitHeight: Style.shape.control
    radius: Style.corner(height)
    activeFocusOnTab: push.usable
    color: !push.usable ? Style.control : push.main ? (mouse.containsMouse ? Qt.darker(Style.accentColor, 1.12) : Style.accentColor) : mouse.containsMouse ? Style.cardHover : Style.control
    border.width: push.activeFocus ? 2 : push.main && push.usable ? 0 : Style.edge
    border.color: push.activeFocus ? Style.text : Style.stroke
    Keys.onReturnPressed: if (push.usable) push.clicked()
    Keys.onSpacePressed: if (push.usable) push.clicked()

    Word {
        id: label

        anchors.centerIn: parent
        text: push.text
        color: !push.usable ? Style.dim : push.main ? Style.accentInk : Style.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        enabled: push.usable
        onClicked: push.clicked()
    }
}
