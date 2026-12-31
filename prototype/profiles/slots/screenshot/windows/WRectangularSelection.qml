// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WRectangularSelection.qml), GPL-3.0.
import QtQuick
import qs.pieces
import "../../../styles/windows"

Item {
    id: root

    property bool shown: true
    required property rect area

    opacity: root.shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: Motion.fading(167)
        }
    }

    Cutout {
        id: scrim

        anchors.fill: parent
        tone: ColorUtils.transparentize("#000000", 0.4)
        hole: root.area
    }

    Rectangle {
        id: frame

        visible: root.area.width > 0 && root.area.height > 0
        x: scrim.x0
        y: scrim.y0
        width: scrim.x1 - scrim.x0
        height: scrim.y1 - scrim.y0
        color: "transparent"
        border.width: 1
        border.color: "#FFFFFF"

        // The dark line around the white one: it reads over white windows too
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            color: "transparent"
            border.width: 1
            border.color: "#80000000"
        }
    }
}
