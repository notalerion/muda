// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string text: ""
    property bool current: false
    property bool alarm: false
    signal clicked

    width: words.implicitWidth + 28
    height: 32
    radius: 16
    color: alarm ? ui.red : current ? ui.text : mouse.containsMouse ? ui.hover : "transparent"
    border.width: current || alarm ? 0 : 1
    border.color: ui.line
    opacity: enabled ? 1 : 0.4

    Words {
        id: words

        anchors.centerIn: parent
        ui: root.ui
        text: root.text
        color: root.alarm ? "#ffffff" : root.current ? root.ui.base : root.ui.text
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
