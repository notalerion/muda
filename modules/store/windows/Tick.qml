// SPDX-License-Identifier: GPL-3.0-or-later
// Check box of WinUI, 20 px, with its words
import QtQuick
import "kit" as Kit

Item {
    id: root

    property var ui: null
    property bool on: false
    property string text: ""
    signal toggled

    implicitWidth: 20 + (text ? 8 + label.implicitWidth : 0)
    implicitHeight: Math.max(20, text ? label.height : 0)
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: enabled
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.checked: on
    Accessible.onPressAction: toggled()
    Keys.onSpacePressed: toggled()

    Rectangle {
        id: box

        width: 20
        height: 20
        radius: 4
        color: root.on ? root.ui.accentColor : mouse.containsMouse ? root.ui.hover : "transparent"
        border.width: root.on ? 0 : 1
        border.color: root.ui.strokeStrong

        Glyph {
            visible: root.on
            anchors.centerIn: parent
            ui: root.ui
            size: 12
            name: "check"
            color: root.ui.accentInk
        }
    }

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.margins: -3
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: root.ui.text
    }

    Kit.Words {
        id: label

        visible: text !== ""
        x: 28
        width: parent.width - x
        wrapMode: Text.Wrap
        ui: root.ui
        size: 14
        text: root.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.toggled()
    }
}
