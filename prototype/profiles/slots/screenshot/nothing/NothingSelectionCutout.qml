// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph selection cutout overlay: 4-strip monochrome scrim, crisp white outline,
// Nothing red corner ticks, dotted hairline crosshairs, and dot-matrix size readout.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

Item {
    id: selRoot

    required property GlyphTheme theme
    required property int regionX
    required property int regionY
    required property int regionWidth
    required property int regionHeight
    property bool showSizePill: true
    property bool showCrosshairs: false
    property real cursorX: -1
    property real cursorY: -1

    readonly property bool hasSelection: selRoot.regionWidth > 0 && selRoot.regionHeight > 0
    readonly property int clampedX: Math.max(0, Math.min(Math.round(selRoot.width), selRoot.regionX))
    readonly property int clampedY: Math.max(0, Math.min(Math.round(selRoot.height), selRoot.regionY))
    readonly property int clampedRight: Math.max(selRoot.clampedX, Math.min(Math.round(selRoot.width), selRoot.regionX + selRoot.regionWidth))
    readonly property int clampedBottom: Math.max(selRoot.clampedY, Math.min(Math.round(selRoot.height), selRoot.regionY + selRoot.regionHeight))
    readonly property int boxW: selRoot.clampedRight - selRoot.clampedX
    readonly property int boxH: selRoot.clampedBottom - selRoot.clampedY
    readonly property color scrimColor: selRoot.theme.fade("#000000", selRoot.theme.light ? 0.36 : 0.50)

    // Full scrim when no selection is active
    Rectangle {
        anchors.fill: parent
        visible: !selRoot.hasSelection
        color: selRoot.scrimColor
    }

    // Four scrim strips around the cutout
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
        height: selRoot.boxH
        color: selRoot.scrimColor
    }

    Rectangle {
        visible: selRoot.hasSelection
        x: selRoot.clampedRight
        y: selRoot.clampedY
        width: Math.max(0, selRoot.width - selRoot.clampedRight)
        height: selRoot.boxH
        color: selRoot.scrimColor
    }

    // Subtle hairline crosshairs following cursor when idle in Region mode
    Rectangle {
        visible: selRoot.showCrosshairs && !selRoot.hasSelection && selRoot.cursorX >= 0
        x: Math.round(selRoot.cursorX)
        y: 0
        width: 1
        height: selRoot.height
        color: selRoot.theme.fade("#ffffff", 0.30)
    }

    Rectangle {
        visible: selRoot.showCrosshairs && !selRoot.hasSelection && selRoot.cursorY >= 0
        x: 0
        y: Math.round(selRoot.cursorY)
        width: selRoot.width
        height: 1
        color: selRoot.theme.fade("#ffffff", 0.30)
    }

    // Outer 1px dark contrast halo
    Rectangle {
        visible: selRoot.hasSelection
        x: Math.max(0, selRoot.clampedX - 1)
        y: Math.max(0, selRoot.clampedY - 1)
        width: selRoot.boxW + 2
        height: selRoot.boxH + 2
        color: "transparent"
        border {
            width: 1
            color: "#88000000"
        }
    }

    // Crisp 1px white selection frame
    Rectangle {
        visible: selRoot.hasSelection
        x: selRoot.clampedX
        y: selRoot.clampedY
        width: selRoot.boxW
        height: selRoot.boxH
        color: "transparent"
        border {
            width: 1
            color: "#ffffff"
        }
    }

    // Corner ticks in Nothing red for high-visibility precision alignment
    Item {
        visible: selRoot.hasSelection && selRoot.boxW >= 18 && selRoot.boxH >= 18
        x: selRoot.clampedX
        y: selRoot.clampedY
        width: selRoot.boxW
        height: selRoot.boxH

        readonly property int tickLen: 8

        // Top-left
        Rectangle { x: -1; y: -1; width: parent.tickLen; height: 2; color: selRoot.theme.accent }
        Rectangle { x: -1; y: -1; width: 2; height: parent.tickLen; color: selRoot.theme.accent }
        // Top-right
        Rectangle { x: parent.width - parent.tickLen + 1; y: -1; width: parent.tickLen; height: 2; color: selRoot.theme.accent }
        Rectangle { x: parent.width - 1; y: -1; width: 2; height: parent.tickLen; color: selRoot.theme.accent }
        // Bottom-left
        Rectangle { x: -1; y: parent.height - 1; width: parent.tickLen; height: 2; color: selRoot.theme.accent }
        Rectangle { x: -1; y: parent.height - parent.tickLen + 1; width: 2; height: parent.tickLen; color: selRoot.theme.accent }
        // Bottom-right
        Rectangle { x: parent.width - parent.tickLen + 1; y: parent.height - 1; width: parent.tickLen; height: 2; color: selRoot.theme.accent }
        Rectangle { x: parent.width - 1; y: parent.height - parent.tickLen + 1; width: 2; height: parent.tickLen; color: selRoot.theme.accent }
    }

    // Live dimensions pill (dot-matrix style readout)
    Rectangle {
        id: sizePill

        visible: selRoot.hasSelection && selRoot.showSizePill
        radius: 14
        color: selRoot.theme.s1
        border {
            width: 1
            color: selRoot.theme.s3
        }
        implicitWidth: sizeRow.implicitWidth + 20
        implicitHeight: 28
        x: Math.max(8, Math.min(selRoot.width - sizePill.implicitWidth - 8, selRoot.clampedX))
        y: selRoot.clampedY >= sizePill.implicitHeight + 12
            ? selRoot.clampedY - sizePill.implicitHeight - 8
            : Math.min(selRoot.height - sizePill.implicitHeight - 8, selRoot.clampedBottom + 8)

        Row {
            id: sizeRow

            anchors.centerIn: parent
            spacing: 6

            GlyphNum {
                anchors.verticalCenter: parent.verticalCenter
                text: String(selRoot.regionWidth)
                px: 14
                color: selRoot.theme.fg
            }

            GlyphLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                px: 10
                color: selRoot.theme.grey
            }

            GlyphNum {
                anchors.verticalCenter: parent.verticalCenter
                text: String(selRoot.regionHeight)
                px: 14
                color: selRoot.theme.fg
            }
        }
    }
}
