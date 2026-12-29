// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ProgressBar {
    id: root

    Behavior on value {
        SmoothedAnimation {
            velocity: Looks.transition.velocity
        }
    }

    implicitHeight: 4
    background: null

    contentItem: Item {
        id: trackContainer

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
