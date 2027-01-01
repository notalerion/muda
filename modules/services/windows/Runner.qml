// SPDX-License-Identifier: GPL-3.0-or-later
// Progress of WinUI: 3 px on a thin line; below 0 it runs from side to side
import QtQuick

Item {
    id: root

    property var ui: null
    property real value: -1
    property bool track: true

    implicitHeight: 3
    clip: true

    Rectangle {
        visible: root.track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 1
        color: root.ui.strokeStrong
        opacity: 0.6
    }

    Rectangle {
        visible: root.value >= 0
        width: parent.width * Math.min(1, root.value)
        height: 3
        radius: 1.5
        color: root.ui.accentColor

        Behavior on width {
            NumberAnimation {
                duration: root.ui.time(200)
            }
        }
    }

    Rectangle {
        id: runner

        visible: root.value < 0
        width: parent.width * 0.35
        height: 3
        radius: 1.5
        color: root.ui.accentColor

        NumberAnimation on x {
            running: runner.visible && root.visible
            loops: Animation.Infinite
            from: -runner.width
            to: root.width
            duration: 1400
            easing.type: Easing.InOutQuad
        }
    }
}
