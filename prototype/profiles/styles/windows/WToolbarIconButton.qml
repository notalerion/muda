// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/looks/WToolbarIconButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

WToolbarButton {
    id: root

    implicitWidth: root.height

    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            icon: root.icon.name
            implicitSize: 18
            color: root.fgColor
        }
    }
}
