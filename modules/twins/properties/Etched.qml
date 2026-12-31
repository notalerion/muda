// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Item {
    id: root

    required property var ui

    width: parent?.width ?? 0
    height: 13

    Rectangle {
        y: 6
        width: parent.width
        height: 1
        color: root.ui.sheet.line
    }
}
