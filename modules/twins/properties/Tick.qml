// SPDX-License-Identifier: GPL-3.0-or-later
// Check box of the classic dialogs: 13 px, blue when on; "some" is the dash for mixed files
import QtQuick
import "../kit"

Item {
    id: root

    property var ui: null
    property string text: ""
    property bool on: false
    property bool some: false
    signal toggled

    implicitWidth: label.text ? 19 + label.implicitWidth : 13
    implicitHeight: 17
    activeFocusOnTab: enabled
    Keys.onSpacePressed: root.toggled()

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 13
        height: 13
        radius: 3
        color: root.on || root.some ? (root.enabled ? root.ui.accentColor : root.ui.off) : root.ui.sheet.field
        border.color: root.on || root.some ? color : !root.enabled ? root.ui.sheet.edgeOff : mouse.containsMouse || root.activeFocus ? root.ui.accentColor : root.ui.sheet.mark

        Icon {
            visible: root.on && !root.some
            anchors.centerIn: parent
            size: 10
            name: "check"
            color: root.ui.accentInk
        }

        Rectangle {
            visible: root.some
            anchors.centerIn: parent
            width: 7
            height: 1
            color: root.ui.accentInk
        }
    }

    Words {
        id: label

        x: 19
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        text: root.text
        color: root.enabled ? root.ui.text : root.ui.off
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.toggled()
    }
}
