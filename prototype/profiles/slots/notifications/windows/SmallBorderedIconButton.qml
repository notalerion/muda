// Adapted from end-4/dots-hyprland (waffle/notificationCenter/SmallBorderedIconButton.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WBorderedButton {
    id: root

    property string iconName: ""

    implicitWidth: 26
    implicitHeight: 26

    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            genuine: true
            implicitSize: 12
            icon: root.iconName || root.icon.name
            color: root.fgColor
        }
    }
}
