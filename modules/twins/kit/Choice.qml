// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../properties/Tick.qml, larger, round for one of several, with a line about it
import QtQuick

Rectangle {
    id: root

    required property var ui
    property string text: ""
    property string about: ""
    property bool on: false
    property bool round: false
    signal chosen

    implicitHeight: words.height + 16
    radius: 4
    color: enabled && mouse.containsMouse ? ui.hover : "transparent"
    border.width: activeFocus ? 2 : 0
    border.color: ui.accentColor
    activeFocusOnTab: enabled
    Keys.onSpacePressed: root.chosen()

    Rectangle {
        x: 8
        y: 9
        width: 18
        height: 18
        radius: root.round ? 9 : 4
        color: root.on ? (root.enabled ? root.ui.accentColor : root.ui.off) : root.ui.control
        border.color: root.on ? color : root.ui.dim

        Rectangle {
            visible: root.on && root.round
            anchors.centerIn: parent
            width: 8
            height: 8
            radius: 4
            color: root.ui.accentInk
        }
        Icon {
            visible: root.on && !root.round
            anchors.centerIn: parent
            size: 12
            name: "check"
            color: root.ui.accentInk
        }
    }

    Column {
        id: words

        x: 38
        y: 8
        width: parent.width - 46
        spacing: 2

        Words {
            width: parent.width
            ui: root.ui
            size: 14
            color: root.enabled ? root.ui.text : root.ui.off
            text: root.text
        }
        Words {
            width: parent.width
            ui: root.ui
            wrapMode: Text.Wrap
            color: root.enabled ? root.ui.dim : root.ui.off
            text: root.about
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.chosen()
    }
}
