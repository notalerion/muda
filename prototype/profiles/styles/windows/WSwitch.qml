// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

Switch {
    id: root

    implicitWidth: 40
    implicitHeight: 20
    property real indicatorHeight: 12
    property real indicatorPressedHeight: 14
    property real indicatorPressedWidth: 17
    property color checkedColor: Looks.colors.accent
    property color uncheckedColor: Looks.colors.bg1
    property color borderColor: Looks.colors.controlBgInactive
    readonly property real indicatorPressedWidthDiff: root.indicatorPressedWidth - root.indicatorHeight

    background: Rectangle {
        width: parent.width
        height: parent.height
        radius: height / 2
        color: root.checked ? root.checkedColor : root.uncheckedColor
        border.width: 1
        border.color: root.checked ? root.checkedColor : root.borderColor

        Behavior on color {
            ColorFade {}
        }
        Behavior on border.color {
            ColorFade {}
        }
    }

    indicator: Rectangle {
        implicitWidth: (root.pressed || root.down) ? root.indicatorPressedWidth : root.indicatorHeight
        implicitHeight: (root.pressed || root.down) ? root.indicatorPressedHeight : root.indicatorHeight
        radius: height / 2
        color: root.checked ? Looks.colors.accentFg : root.borderColor
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.checked ? (24 - ((root.pressed || root.down) ? root.indicatorPressedWidthDiff : 0)) : ((root.pressed || root.down) ? 3 : 4)

        Behavior on anchors.leftMargin {
            Move {
                ms: 250
            }
        }
        Behavior on implicitWidth {
            Move {}
        }
        Behavior on implicitHeight {
            Move {}
        }
        Behavior on color {
            ColorFade {}
        }
    }
}
