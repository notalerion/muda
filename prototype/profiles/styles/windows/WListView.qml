// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ListView {
    boundsBehavior: Flickable.DragOverBounds
    ScrollBar.vertical: WScrollBar {}

    displaced: Transition {
        NumberAnimation {
            property: "y"
            duration: 250
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }
    }
}
