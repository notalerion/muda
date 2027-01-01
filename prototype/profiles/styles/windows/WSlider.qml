// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls
import qs.pieces

Slider {
    id: root

    property var level: undefined
    readonly property real mark: 1 / root.to
    readonly property real wanted: root.pressed ? Loud.held(root.value / root.to, root.mark) * root.to : root.value
    readonly property real shownPosition: root.pressed ? Loud.held(root.visualPosition, root.mark) : root.visualPosition
    property real trackWidth: 4
    property string tooltipContent: `${Math.round(root.wanted * 100)}`
    property bool scrollable: false
    readonly property color ink: root.enabled ? Looks.colors.accent : Looks.colors.subfg

    value: Number(root.level ?? 0)
    onPressedChanged: {
        if (!root.pressed && root.level !== undefined)
            root.value = Qt.binding(() => Number(root.level));
    }
    stepSize: 0.02
    leftPadding: 0
    rightPadding: 0
    implicitHeight: handleCircle.implicitHeight

    Behavior on value {
        enabled: root.visible

        SmoothedAnimation {
            velocity: Motion.velocity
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
            if (event.angleDelta.y === 0)
                return;
            if (event.angleDelta.y > 0)
                root.increase();
            else
                root.decrease();
            root.moved();
        }

        Rectangle {
            visible: root.mark < 1
            anchors.verticalCenter: parent.verticalCenter
            x: root.mark * (parent.width - handleCircle.diameter) + (handleCircle.diameter - width) / 2
            width: 2
            height: 12
            radius: 1
            color: Looks.colors.controlBg
        }

        Rectangle {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            topLeftRadius: root.trackWidth / 2
            bottomLeftRadius: root.trackWidth / 2
            color: root.ink
            implicitHeight: root.trackWidth
            width: bgArea.width * root.shownPosition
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
            width: bgArea.width * (1 - root.shownPosition)
        }
    }

    handle: Circle {
        id: handleCircle

        anchors.verticalCenter: parent.verticalCenter
        x: root.shownPosition * (root.width - diameter)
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
            color: root.ink

            Behavior on diameter {
                Move {
                    ms: 250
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
