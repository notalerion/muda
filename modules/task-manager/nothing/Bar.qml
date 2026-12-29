// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic

ScrollBar {
    id: root

    property var ui: null

    width: 8
    policy: size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    contentItem: Rectangle {
        radius: 2
        color: root.hovered || root.pressed ? root.ui?.dim ?? "white" : root.ui?.line ?? "grey"
    }
}
