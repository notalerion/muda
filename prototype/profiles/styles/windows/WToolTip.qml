// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

StyledToolTip {
    id: root

    property Item realContentItem: WText {
        text: root.text
        font: root.font
        anchors.centerIn: parent
    }

    font {
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.normal
        weight: Looks.font.weight.regular
    }

    verticalPadding: 8
    horizontalPadding: 10
    delay: 400

    contentItem: WToolTipContent {
        realContentItem: root.realContentItem
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }
}
