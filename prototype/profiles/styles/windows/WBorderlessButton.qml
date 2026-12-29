// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

Button {
    id: root

    implicitHeight: 36

    property color colBackground: ColorUtils.transparentize(Looks.colors.bg1)
    property color colBackgroundHover: Looks.colors.bg1Hover
    property color colBackgroundActive: Looks.colors.bg1Active
    property color colForeground: Looks.colors.fg
    property color color: {
        if (!root.enabled)
            return root.colBackground;
        if (root.down)
            return root.colBackgroundActive;
        if ((root.hovered && !root.down) || root.checked)
            return root.colBackgroundHover;
        return root.colBackground;
    }
    property alias radius: background.radius

    background: Rectangle {
        id: background

        radius: Looks.radius.medium
        color: root.color
    }
}
