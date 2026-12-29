// SPDX-License-Identifier: GPL-3.0-or-later
// The small button of the classic dialogs, 75x23, as Windows 11 rounds it
import QtQuick
import "../kit"

Rectangle {
    id: root

    property var ui: null
    property string text: ""
    property bool first: false
    signal clicked

    implicitWidth: Math.max(75, label.implicitWidth + 20)
    implicitHeight: 23
    radius: 4
    activeFocusOnTab: enabled
    color: !enabled ? ui.sheet.disabled : mouse.pressed ? ui.sheet.buttonPressed : mouse.containsMouse ? ui.sheet.buttonHover : ui.sheet.button
    border.color: !enabled ? ui.sheet.edgeOff : first || mouse.containsMouse || activeFocus ? ui.accentColor : ui.sheet.edge
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()

    // Dotted line of the keyboard focus
    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.margins: 2
        radius: 2
        color: "transparent"
        border.color: root.ui.off
    }

    Words {
        id: label

        anchors.centerIn: parent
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
