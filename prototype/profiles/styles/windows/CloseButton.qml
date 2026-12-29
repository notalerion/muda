// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

Button {
    id: root

    implicitHeight: 32
    implicitWidth: 32
    property alias radius: closeButtonBg.radius

    background: Rectangle {
        id: closeButtonBg

        z: 1
        opacity: root.hovered ? 1 : 0
        color: root.pressed ? Looks.colors.dangerActive : Looks.colors.danger

        Behavior on opacity {
            NumberAnimation {
                duration: 120
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }
    }

    // The button stretches its content, so the 10 px glyph sits in an item of its own
    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            icon: "caption-close"
            implicitSize: 10
            color: root.hovered ? "#FFFFFF" : Looks.colors.fg
        }
    }
}
