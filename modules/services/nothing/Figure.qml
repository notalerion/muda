// SPDX-License-Identifier: GPL-3.0-or-later
// One big number in dots with its word; a click shows only what it counts
import QtQuick
import "parts" as Parts

Item {
    id: root

    property var ui: null
    property string name: ""
    property string word: ""
    property int amount: 0
    property bool alarm: false
    property bool current: false
    property int size: 48
    signal clicked

    implicitHeight: size + 34
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${word}: ${amount}`
    Accessible.checked: current
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()

    Parts.Digits {
        id: number

        y: 4
        ui: root.ui
        size: root.size
        color: root.alarm ? root.ui.red : root.ui.text
        text: root.ui.model.ready ? root.amount : "-"
    }

    Parts.Words {
        y: root.size + 8
        width: parent.width
        ui: root.ui
        size: 11
        mono: true
        color: root.current || mouse.containsMouse ? root.ui.text : root.ui.dim
        font.underline: root.current
        text: root.word
    }

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.leftMargin: -8
        radius: 10
        color: "transparent"
        border.color: root.ui.dim
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
