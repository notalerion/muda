// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Pill.qml
import QtQuick

Rectangle {
    id: root

    default property alias content: row.data
    property alias spacing: row.spacing
    property real pad: 10

    width: row.width + root.pad * 2
    height: 56
    radius: height / 2
    color: Theme.s1
    border { width: 1; color: Theme.s2 }

    MouseArea { anchors.fill: parent }
    Row { id: row; anchors.centerIn: parent }
}
