// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

WButton {
    id: root

    colBackground: Looks.colors.bg2
    colBackgroundHover: Looks.colors.bg2Hover
    colBackgroundActive: Looks.colors.bg2Active
    property color colBorder: Looks.colors.bg2Border
    property color colBorderToggled: Looks.colors.accent
    borderColor: root.checked ? root.colBorderToggled : root.colBorder
    borderWidth: root.pressed ? 2 : 1
}
