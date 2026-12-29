// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ProgressBar {
    id: root

    property color accentColor: Looks.colors.accent
    property color trackColor: "transparent"

    indeterminate: true
    implicitWidth: 160
    implicitHeight: 4
    background: Rectangle {
        radius: height / 2
        color: root.trackColor
    }

    contentItem: Item {
        id: track

        clip: true

        Rectangle {
            id: bar

            property real progress: 0

            y: 0
            height: track.height
            radius: height / 2
            color: root.accentColor
            width: Math.max(track.width * 0.35, 16)
            x: (track.width + width) * bar.progress - width

            NumberAnimation on progress {
                running: root.visible && root.indeterminate
                loops: Animation.Infinite
                from: 0
                to: 1
                duration: 1200
                easing.type: Easing.InOutCubic
            }
        }
    }
}
