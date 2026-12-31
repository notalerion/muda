// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/styles/nothing/DotMark.qml
// Eight dots in a ring around one: a mark that a start button can carry in any style
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property color dotColor: "#ffffff"
    property color centerColor: "#d71921"

    implicitWidth: 20
    implicitHeight: 20

    Repeater {
        model: 8

        Rectangle {
            required property int index

            readonly property real angle: (index / 8) * Math.PI * 2

            x: root.width / 2 + Math.cos(angle) * 7 - 1
            y: root.height / 2 + Math.sin(angle) * 7 - 1
            width: 2
            height: 2
            radius: 1
            color: root.dotColor
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 5
        height: 5
        radius: 2.5
        color: root.centerColor
    }
}
