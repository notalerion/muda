// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/styles/windows/StyledIndeterminateProgressBar.qml
import QtQuick

Item {
    id: root

    property alias color: bar.color
    property real progress: 0

    clip: true

    Rectangle {
        id: bar

        x: (root.width + width) * root.progress - width
        width: Math.max(root.width * 0.35, 16)
        height: root.height
        radius: height / 2
    }

    NumberAnimation on progress {
        running: root.visible
        loops: Animation.Infinite
        from: 0
        to: 1
        duration: 1200
        easing.type: Easing.InOutCubic
    }
}
