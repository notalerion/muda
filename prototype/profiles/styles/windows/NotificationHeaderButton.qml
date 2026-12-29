// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

WBorderlessButton {
    id: root

    property real implicitSize: 16

    Layout.fillWidth: false
    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize
    color: "transparent"
    colForeground: root.hovered && !root.pressed ? Looks.colors.fg : Looks.colors.fg1

    Behavior on colForeground {
        animation: Looks.transition.color.createObject(root)
    }

    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            genuine: true
            implicitSize: Math.min(12, Math.round(root.implicitSize))
            icon: root.icon.name
            color: root.colForeground
        }
    }
}
