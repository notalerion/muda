// SPDX-License-Identifier: GPL-3.0-or-later
// From: Summary.qml and Details.qml: a card that can be pressed
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string says: ""
    signal clicked

    radius: 4
    color: mouse.pressed ? ui.pressed : mouse.containsMouse ? ui.controlHover : ui.card
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? ui.text : ui.cardStroke
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: says
    Accessible.onPressAction: root.clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
