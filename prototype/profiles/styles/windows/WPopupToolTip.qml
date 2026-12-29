// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

PopupToolTip {
    id: root

    property Item realContentItem: WText {
        text: root.text
        anchors.centerIn: parent
    }

    property real visualMargin: 11
    verticalPadding: 7
    horizontalPadding: 9
    verticalMargin: root.visualMargin
    horizontalMargin: root.visualMargin

    contentItem: WToolTipContent {
        realContentItem: root.realContentItem
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }
}
