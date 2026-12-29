// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

TabButton {
    id: root

    implicitWidth: 38
    implicitHeight: 32
    padding: 0

    background: null
    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            icon: root.icon.name
            color: root.icon.color
            implicitSize: 18
        }
    }
}
