// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

TabBar {
    id: root

    implicitHeight: 32

    background: Rectangle {
        id: track

        radius: Looks.radius.medium
        color: Looks.colors.bgPanelFooter
        border {
            color: ColorUtils.transparentize(Looks.colors.bg0Border, 0.7)
            width: 1
        }

        Rectangle {
            id: indicator

            visible: root.count > 0
            anchors {
                top: track.top
                bottom: track.bottom
                left: track.left
                leftMargin: root.currentIndex * (root.width / Math.max(1, root.count))

                Behavior on leftMargin {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                    }
                }
            }
            radius: Looks.radius.medium
            color: Looks.colors.bg2Base
            border {
                color: Looks.colors.bg0Border
                width: 1
            }
            width: root.width / Math.max(1, root.count)

            Rectangle {
                anchors {
                    horizontalCenter: indicator.horizontalCenter
                    bottom: indicator.bottom
                    bottomMargin: 1
                }
                implicitWidth: pressDetector.pressed ? 16 : 12
                implicitHeight: 3
                radius: height / 2
                color: Looks.colors.accent
            }
        }
    }

    TapHandler {
        id: pressDetector

        acceptedButtons: Qt.LeftButton
    }
}
