// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Shows where the keyboard is, around something that is as bright as the ring itself
Rectangle {
    anchors.fill: parent
    anchors.margins: -4
    visible: parent.activeFocus
    radius: parent.radius + 4
    color: "transparent"
    border.width: 2
    border.color: Look.fg
}
