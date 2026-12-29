// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Rectangle {
    id: root

    required property Item target
    z: 0

    anchors {
        fill: root.target
        margins: -root.border.width
    }

    border.color: Looks.colors.ambientShadow
    border.width: 1
    color: "transparent"
    radius: ((root.target as Rectangle)?.radius ?? Looks.radius.medium) + root.border.width
}
