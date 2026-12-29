// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

MouseArea {
    id: root

    property real radius: Looks.radius.medium
    hoverEnabled: true

    property color colBackground: ColorUtils.transparentize(Looks.colors.bg2)
    property color colBackgroundHover: Looks.colors.bg2Hover
    property color colBackgroundActive: Looks.colors.bg2Active
    property color colBorder: ColorUtils.transparentize(Looks.colors.bg2Border)
    property color colBorderHover: Looks.colors.bg2Border

    property color color: root.containsMouse ? (root.pressed ? root.colBackgroundActive : root.colBackgroundHover) : root.colBackground
    property color borderColor: root.containsMouse ? root.colBorderHover : root.colBorder

    property Item background: Rectangle {
        parent: root
        z: -1 // created after the content, so it would cover it
        anchors.fill: parent
        color: root.color
        radius: root.radius
        border.color: root.borderColor
        border.width: 1
    }
}
