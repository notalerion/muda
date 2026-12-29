// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    property Item contentItem: null
    property real radius: Looks.radius.large
    property alias color: contentRect.color
    property alias border: borderRect
    property alias borderColor: borderRect.border.color
    property alias borderWidth: borderRect.border.width
    // qmllint disable missing-property
    readonly property bool shown: root.visible && (root.QsWindow.window?.visible ?? true)
    // qmllint enable missing-property

    implicitWidth: borderRect.implicitWidth
    implicitHeight: borderRect.implicitHeight

    WRectangularShadow {
        target: borderRect
        visible: root.shown
    }

    Rectangle {
        id: borderRect

        z: 1
        color: "transparent"
        radius: root.radius
        border.color: Looks.colors.bg2Border
        border.width: 1
        implicitWidth: (root.contentItem?.implicitWidth ?? 0) + border.width * 2
        implicitHeight: (root.contentItem?.implicitHeight ?? 0) + border.width * 2
        anchors.fill: contentRect
        anchors.margins: -border.width
    }

    // A click on an empty place of the panel is not a click beside it, which would close it
    MouseArea {
        anchors.fill: contentRect
        acceptedButtons: Qt.AllButtons
    }

    // Round for the content too: `clip` of a Rectangle cuts square, and the pages show in the corners
    ClippingRectangle {
        id: contentRect

        anchors.centerIn: parent
        z: 0
        color: Looks.colors.bgPanelFooterBackground
        implicitWidth: root.contentItem?.implicitWidth ?? 0
        implicitHeight: root.contentItem?.implicitHeight ?? 0
        radius: Math.max(0, root.radius - borderRect.border.width)
        children: root.contentItem ? [root.contentItem] : []
    }
}
