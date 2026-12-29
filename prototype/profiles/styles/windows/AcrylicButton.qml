// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

WButton {
    id: root

    colBackground: Looks.colors.bg1
    colBackgroundHover: Looks.colors.bg1Hover
    colBackgroundActive: Looks.colors.bg1Active
    property color colBackgroundBorder: ColorUtils.transparentize(root.color, (root.checked || root.hovered) ? Looks.backgroundTransparency : 0)
    property alias shinyColor: background.borderColor

    color: {
        if (root.down)
            return root.colBackgroundActive;
        if ((root.hovered && !root.down) || root.checked)
            return root.colBackgroundHover;
        return root.colBackground;
    }

    background: AcrylicRectangle {
        id: background

        shiny: (root.hovered && !root.down) || root.checked
        color: root.color
        radius: Looks.radius.medium
        border.width: 1
        border.color: root.colBackgroundBorder

        Behavior on border.color {
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }
    }
}
