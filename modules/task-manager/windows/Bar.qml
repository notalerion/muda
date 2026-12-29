// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic

ScrollBar {
    id: root

    property var ui: null

    width: 12
    policy: size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    contentItem: Item {
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: root.hovered || root.pressed ? 1 : 2
            width: root.hovered || root.pressed ? 6 : 2
            height: parent.height
            radius: 3
            color: root.ui?.dark ? "#9b9b9b" : "#8a8a8a"
        }
    }
}
