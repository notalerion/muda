// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ProgressBar {
    id: root

    Behavior on value {
        SmoothedAnimation {
            velocity: Motion.velocity
        }
    }

    implicitHeight: 4
    background: null

    contentItem: Item {
        id: trackContainer

        Rectangle {
            visible: root.to > 1
            anchors.verticalCenter: parent.verticalCenter
            x: (parent.width - width) / root.to
            width: 2
            height: 10
            radius: 1
            color: Looks.colors.controlBg
        }

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            radius: root.implicitHeight / 2
            color: Looks.colors.controlBg
            implicitHeight: root.implicitHeight
        }

        Rectangle {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            radius: root.implicitHeight / 2
            color: Looks.colors.accent
            implicitHeight: root.implicitHeight
            width: trackContainer.width * root.visualPosition
        }
    }
}
