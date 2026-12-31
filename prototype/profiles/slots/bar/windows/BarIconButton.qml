// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarIconButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

BarButton {
    id: root

    property string iconName: ""
    property alias iconSource: iconContent.source
    property alias iconSize: iconContent.implicitSize
    property alias iconGenuine: iconContent.genuine
    property alias iconRotation: iconContent.rotation
    property alias iconMonochrome: iconContent.monochrome
    property alias iconScale: iconContent.scale
    property alias iconColor: iconContent.color
    property alias tooltipText: tooltip.text
    property alias barAtBottom: tooltip.barAtBottom
    property alias overlayingItems: iconContent.data

    implicitWidth: 32

    contentItem: Item {
        anchors.centerIn: parent
        implicitWidth: iconContent.implicitWidth
        implicitHeight: iconContent.implicitHeight

        FluentIcon {
            id: iconContent

            anchors.centerIn: parent
            implicitSize: 16
            icon: root.iconName
            monochrome: false
            color: root.fg
        }
    }

    BarToolTip {
        id: tooltip

        extraVisibleCondition: root.shouldShowTooltip && !root.checked && tooltip.text !== ""
    }
}
