// SPDX-License-Identifier: GPL-3.0-or-later
// A window of a block game: black edge without corners, light from the top left
import QtQuick

Item {
    id: root

    property color ground: "#c6c6c6"
    property color light: "#ffffff"
    property color dark: "#555555"

    Rectangle {
        x: 2
        width: root.width - 4
        height: root.height
        color: "#000000"
    }
    Rectangle {
        y: 2
        width: root.width
        height: root.height - 4
        color: "#000000"
    }
    Rectangle {
        x: 1
        y: 1
        width: root.width - 2
        height: root.height - 2
        color: "#000000"
    }
    Rectangle {
        x: 1
        y: 1
        width: root.width - 4
        height: root.height - 4
        color: root.light
    }
    Rectangle {
        x: 3
        y: 3
        width: root.width - 4
        height: root.height - 4
        color: root.dark
    }
    Rectangle {
        x: 3
        y: 3
        width: root.width - 6
        height: root.height - 6
        color: root.ground
    }
}
