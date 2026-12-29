// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

WButton {
    id: root

    implicitHeight: 40
    implicitWidth: contentItem.implicitWidth + 30
    color: "transparent"

    contentItem: Item {
        anchors.centerIn: parent
        implicitWidth: buttonText.implicitWidth
        implicitHeight: buttonText.implicitHeight

        WText {
            id: buttonText

            anchors.centerIn: parent
            color: root.pressed ? Looks.colors.fg : Looks.colors.fg1
            text: root.text
        }
    }
}
