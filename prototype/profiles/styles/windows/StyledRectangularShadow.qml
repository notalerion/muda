// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Effects

RectangularShadow {
    id: root

    required property Item target

    anchors.fill: root.target
    radius: (root.target as Rectangle)?.radius ?? Looks.radius.large
    blur: 10
    offset: Qt.vector2d(0.0, 1.0)
    spread: 1
    color: Looks.colors.shadow
    cached: true
}
