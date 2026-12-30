// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A small round button
Rectangle {
    id: root

    property var kit: null
    property string text: ""
    // Red: this cannot be taken back
    property bool bad: false
    readonly property color ink: (root.bad ? root.kit?.danger : root.kit?.fg) ?? "#f2f2f2"

    property color textColor: !root.over ? root.ink : root.bad ? "#ffffff" : (root.kit?.cardColor ?? "#0e0e0e")

    readonly property bool over: root.enabled && area.containsMouse

    signal clicked

    width: label.width + 26
    height: 30
    radius: 15
    opacity: root.enabled ? 1 : 0.4
    color: root.over ? root.ink : "transparent"
    border.width: 1
    border.color: (root.bad ? root.kit?.danger : root.kit?.inputBorder) ?? "#2a2a2a"

    Text {
        id: label

        anchors.centerIn: parent
        text: root.text
        color: root.textColor
        font.family: root.kit?.monoFont ?? "Space Mono"
        font.pixelSize: 11
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
