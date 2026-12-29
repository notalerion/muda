// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/windows"

// The buttons at the bottom right of an open row
WButton {
    id: root

    property bool accent: false

    horizontalAlignment: Text.AlignHCenter
    checked: root.accent
    colBackground: Looks.colors.bg2
    colBackgroundHover: Looks.colors.bg2Hover
    colBackgroundActive: Looks.colors.bg2Active
    opacity: root.enabled ? 1 : 0.4
    border.width: root.accent ? 0 : 1
    border.color: Looks.colors.bg2Border
    implicitHeight: 32
    implicitWidth: 148
}
