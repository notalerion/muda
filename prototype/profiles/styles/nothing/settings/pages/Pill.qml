// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A small round button
Rectangle {
    id: root

    property var kit: null
    property string text: ""

    signal clicked

    width: label.width + 26
    height: 30
    radius: 15
    opacity: root.enabled ? 1 : 0.4
    color: area.containsMouse ? (root.kit?.fg ?? "#f2f2f2") : "transparent"
    border.width: 1
    border.color: root.kit?.inputBorder ?? "#2a2a2a"

    Text {
        id: label

        anchors.centerIn: parent
        text: root.text
        color: (area.containsMouse ? root.kit?.cardColor : root.kit?.fg) ?? "#f2f2f2"
        font.family: root.kit?.monoFont ?? "Space Mono"
        font.pixelSize: 11
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
