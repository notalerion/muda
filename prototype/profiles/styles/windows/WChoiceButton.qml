// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

WButton {
    id: root

    property bool animateChoiceHighlight: true

    Layout.fillWidth: true
    implicitWidth: contentItem.implicitWidth
    horizontalPadding: 10
    verticalPadding: 11
    buttonSpacing: 8
    fgColor: root.colForeground

    color: {
        if (root.checked) {
            if (root.down)
                return root.colBackgroundHover;
            if (root.hovered)
                return root.colBackgroundActive;
            return root.colBackgroundHover;
        }
        if (root.down)
            return root.colBackgroundActive;
        if (root.hovered)
            return root.colBackgroundHover;
        return root.colBackground;
    }

    background: Rectangle {
        id: backgroundRect

        radius: Looks.radius.medium
        color: root.color

        Behavior on color {
            enabled: root.animateChoiceHighlight
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        WFadeLoader {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            shown: root.checked
            sourceComponent: Rectangle {
                implicitWidth: 3
                implicitHeight: 3
                radius: width / 2
                color: Looks.colors.accent
                property bool forceZeroHeight: true
                height: forceZeroHeight ? 0 : Math.max(16, backgroundRect.height - 36)
                Component.onCompleted: forceZeroHeight = false

                Behavior on height {
                    enabled: root.animateChoiceHighlight
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                    }
                }
            }
        }
    }
}
