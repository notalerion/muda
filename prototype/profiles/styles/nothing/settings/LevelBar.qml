// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "pages"

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    radius: 8
    clip: true
    color: "transparent"
    border.width: 1
    border.color: root.kit?.inputBorder ?? "#2a2a2a"

    Dots {
        x: 9
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 14
        visible: Number(root.control?.level ?? 0) > 0
        kit: root.kit
        level: Number(root.control?.level ?? 0)
    }
}
