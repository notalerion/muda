// SPDX-License-Identifier: GPL-3.0-or-later
// New: the strip of buttons of Arrange and Backdrop, which each had one
import QtQuick

Rectangle {
    id: root

    required property var look
    default property alias content: row.data

    width: row.implicitWidth + 16
    height: 44
    radius: root.look.windows ? 8 : 22
    color: root.look.over
    border.width: 1
    border.color: root.look.line

    MouseArea {
        anchors.fill: parent
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 4
    }
}
