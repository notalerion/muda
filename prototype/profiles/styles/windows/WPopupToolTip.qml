// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick

PopupToolTip {
    id: root

    property real visualMargin: 11
    verticalPadding: 7
    horizontalPadding: 9
    verticalMargin: root.visualMargin
    horizontalMargin: root.visualMargin

    contentComponent: Component {
        WToolTipContent {
            horizontalPadding: root.horizontalPadding
            verticalPadding: root.verticalPadding
            realContentItem: WText {
                text: root.text
                anchors.centerIn: parent
            }
        }
    }
}
