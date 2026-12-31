// SPDX-License-Identifier: GPL-3.0-or-later
// A row of a list: lighter under the pointer, a bar in the accent at the chosen one
// New: calculator.qml, Converter, Keypad, Records, notepad/Settings and properties/AppList each had it
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property bool current: false
    property bool filled: current
    signal clicked
    signal doubleClicked

    radius: 4
    color: mouse.containsMouse || filled ? ui.hover : "transparent"

    Rectangle {
        visible: root.current
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: 16
        radius: 1.5
        color: root.ui.accentColor
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
        onDoubleClicked: root.doubleClicked()
    }
}
