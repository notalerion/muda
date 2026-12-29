// SPDX-License-Identifier: GPL-3.0-or-later
// Sizes of WinUI's CheckBox (microsoft/microsoft-ui-xaml, MIT): box 20, gap 8
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../../styles/windows"

CheckBox {
    id: root

    padding: 0
    spacing: 8

    indicator: Rectangle {
        y: (root.height - height) / 2
        width: 20
        height: 20
        radius: Looks.radius.medium
        color: root.checked ? Looks.colors.accent : root.hovered ? Looks.colors.bg2Hover : Looks.colors.bg2
        border.width: root.checked ? 0 : 1
        border.color: Looks.colors.controlBg

        FluentIcon {
            anchors.centerIn: parent
            visible: root.checked
            icon: "checkmark"
            implicitSize: 12
            color: Looks.colors.accentFg
        }
    }

    contentItem: WText {
        leftPadding: 28
        verticalAlignment: Text.AlignVCenter
        text: root.text
        font.pixelSize: Looks.font.pixelSize.large
    }
}
