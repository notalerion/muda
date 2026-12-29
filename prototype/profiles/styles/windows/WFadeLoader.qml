// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Loader {
    id: root

    property bool shown: true
    property alias fade: opacityBehavior.enabled
    property alias animation: opacityBehavior.animation

    opacity: root.shown ? 1 : 0
    visible: root.opacity > 0
    active: root.opacity > 0

    Behavior on opacity {
        id: opacityBehavior

        NumberAnimation {
            duration: 120
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }
    }
}
