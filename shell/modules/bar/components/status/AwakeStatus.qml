// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// A cup while the machine is kept awake, with the time that is left
Column {
    id: root

    required property color colour

    visible: Power.awake
    spacing: 0

    MaterialIcon {
        fontStyle: Tokens.font.icon.medium
        anchors.horizontalCenter: parent.horizontalCenter
        text: "coffee"
        color: root.colour
        fill: 1
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: text !== ""
        text: AwakeText.left
        color: root.colour
        font: Tokens.font.label.small
    }
}
