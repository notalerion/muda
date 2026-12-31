// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WRectangularSelection.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

Item {
    id: selRoot

    property bool shown: true

    opacity: selRoot.shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: 167
        }
    }

    required property int regionX
    required property int regionY
    required property int regionWidth
    required property int regionHeight

    readonly property bool hasSelection: selRoot.regionWidth > 0 && selRoot.regionHeight > 0

    Cutout {
        id: scrim

        anchors.fill: parent
        tone: ColorUtils.transparentize("#000000", 0.4)
        hole: selRoot.hasSelection ? Qt.rect(selRoot.regionX, selRoot.regionY, selRoot.regionWidth, selRoot.regionHeight) : Qt.rect(0, 0, 0, 0)
    }

    // The dark line around the white one: it reads over white windows too
    Rectangle {
        visible: selRoot.hasSelection
        anchors.fill: frame
        anchors.margins: -1
        color: "transparent"
        border.width: 1
        border.color: "#80000000"
    }

    Rectangle {
        id: frame

        visible: selRoot.hasSelection
        x: scrim.x0
        y: scrim.y0
        width: scrim.x1 - scrim.x0
        height: scrim.y1 - scrim.y0
        color: "transparent"
        border.width: 1
        border.color: "#FFFFFF"
    }
}
