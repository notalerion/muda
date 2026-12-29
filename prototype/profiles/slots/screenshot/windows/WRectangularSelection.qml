// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WRectangularSelection.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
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
    readonly property int clampedX: Math.max(0, Math.min(Math.round(selRoot.width), selRoot.regionX))
    readonly property int clampedY: Math.max(0, Math.min(Math.round(selRoot.height), selRoot.regionY))
    readonly property int clampedRight: Math.max(selRoot.clampedX, Math.min(Math.round(selRoot.width), selRoot.regionX + selRoot.regionWidth))
    readonly property int clampedBottom: Math.max(selRoot.clampedY, Math.min(Math.round(selRoot.height), selRoot.regionY + selRoot.regionHeight))
    readonly property color scrimColor: ColorUtils.transparentize("#000000", 0.4)

    // Full scrim when no selection is active.
    Rectangle {
        anchors.fill: parent
        visible: !selRoot.hasSelection
        color: selRoot.scrimColor
    }

    // Four scrim strips around the active cutout (avoids oversized border overdraw).
    Rectangle {
        visible: selRoot.hasSelection
        x: 0
        y: 0
        width: selRoot.width
        height: selRoot.clampedY
        color: selRoot.scrimColor
    }

    Rectangle {
        visible: selRoot.hasSelection
        x: 0
        y: selRoot.clampedBottom
        width: selRoot.width
        height: Math.max(0, selRoot.height - selRoot.clampedBottom)
        color: selRoot.scrimColor
    }

    Rectangle {
        visible: selRoot.hasSelection
        x: 0
        y: selRoot.clampedY
        width: selRoot.clampedX
        height: selRoot.clampedBottom - selRoot.clampedY
        color: selRoot.scrimColor
    }

    Rectangle {
        visible: selRoot.hasSelection
        x: selRoot.clampedRight
        y: selRoot.clampedY
        width: Math.max(0, selRoot.width - selRoot.clampedRight)
        height: selRoot.clampedBottom - selRoot.clampedY
        color: selRoot.scrimColor
    }

    // Crisp selection outline with 1px dark outer contrast halo so it reads over white windows too.
    Rectangle {
        visible: selRoot.hasSelection
        x: Math.max(0, selRoot.clampedX - 1)
        y: Math.max(0, selRoot.clampedY - 1)
        width: (selRoot.clampedRight - selRoot.clampedX) + 2
        height: (selRoot.clampedBottom - selRoot.clampedY) + 2
        color: "transparent"
        border {
            width: 1
            color: "#80000000"
        }
    }

    Rectangle {
        id: frame

        visible: selRoot.hasSelection
        x: selRoot.clampedX
        y: selRoot.clampedY
        width: selRoot.clampedRight - selRoot.clampedX
        height: selRoot.clampedBottom - selRoot.clampedY
        color: "transparent"
        border {
            width: 1
            color: "#FFFFFF"
        }
    }
}
