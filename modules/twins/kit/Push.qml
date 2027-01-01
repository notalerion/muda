// SPDX-License-Identifier: GPL-3.0-or-later
// From: Question.qml, its buttons
import QtQuick

Rectangle {
    id: root

    required property var ui
    property string text: ""
    property bool first: false
    signal clicked

    implicitWidth: Math.max(80, label.implicitWidth + 28)
    implicitHeight: 32
    radius: 4
    color: first && enabled ? ui.accentColor : ui.control
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? ui.text : first && enabled ? color : ui.stroke
    opacity: mouse.pressed ? 0.8 : mouse.containsMouse ? 0.9 : 1
    activeFocusOnTab: enabled
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()

    Words {
        id: label

        anchors.centerIn: parent
        ui: root.ui
        size: 14
        text: root.text
        color: !root.enabled ? root.ui.off : root.first ? root.ui.accentInk : root.ui.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
