// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

Slider {
    id: root

    property real trackWidth: 4
    property string tooltipContent: `${Math.round(root.value * 100)}`
    property bool scrollable: false

    stepSize: 0.02
    leftPadding: 0
    rightPadding: 0
    implicitHeight: handleCircle.implicitHeight

    Behavior on value {
        SmoothedAnimation {
            velocity: Looks.transition.velocity
        }
    }

    background: MouseArea {
        id: bgArea

        anchors.fill: parent
        onWheel: event => {
            if (!root.scrollable) {
                event.accepted = false;
                return;
            }
            if (event.angleDelta.y > 0) {
                root.value = Math.min(root.value + root.stepSize, root.to);
                root.moved();
            } else if (event.angleDelta.y < 0) {
                root.value = Math.max(root.value - root.stepSize, root.from);
                root.moved();
            }
        }

        Rectangle {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            topLeftRadius: root.trackWidth / 2
            bottomLeftRadius: root.trackWidth / 2
            color: Looks.colors.accent
            implicitHeight: root.trackWidth
            width: bgArea.width * root.visualPosition
        }

        Rectangle {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            topRightRadius: root.trackWidth / 2
            bottomRightRadius: root.trackWidth / 2
            color: Looks.colors.controlBg
            implicitHeight: root.trackWidth
            width: bgArea.width * (1 - root.visualPosition)
        }
    }

    handle: Circle {
        id: handleCircle

        anchors.verticalCenter: parent.verticalCenter
        x: root.visualPosition * (root.width - diameter)
        diameter: 20
        color: Looks.colors.controlFg

        MouseArea {
            id: handleMouseArea

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        Circle {
            anchors.centerIn: parent
            diameter: root.pressed ? 10 : handleMouseArea.containsMouse ? 14 : 12
            color: Looks.colors.accent

            Behavior on diameter {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                }
            }
        }

        WToolTip {
            alternativeVisibleCondition: root.pressed
            text: root.tooltipContent
            font.pixelSize: Looks.font.pixelSize.larger
            verticalPadding: 3
            horizontalPadding: 8
        }
    }
}
