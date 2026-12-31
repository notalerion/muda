// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Effects

RectangularShadow {
    id: root

    required property Rectangle target
    required property DesktopSkin skin

    anchors.fill: root.target
    radius: root.target.radius
    blur: 10
    spread: 2
    offset: Qt.vector2d(0, 4)
    color: root.skin.shadow
    cached: true
}
