// SPDX-License-Identifier: GPL-3.0-or-later
// A thin line that fills: share from 0 to 1. From: photos/photos.qml
import QtQuick

Rectangle {
    id: root

    required property var ui
    required property real share

    height: 4
    radius: 2
    color: root.ui.stroke

    Rectangle {
        width: parent.width * root.share
        height: parent.height
        radius: parent.radius
        color: root.ui.accentColor
    }
}
