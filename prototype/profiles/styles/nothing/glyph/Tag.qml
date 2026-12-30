// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/glyph/Glyph.qml
// The value beside a bar at the edge; vertical: one below the other
import QtQuick

Rectangle {
    id: root

    default property alias content: box.data
    property bool vertical: false

    width: vertical ? Math.max(52, box.width + 24) : box.width + 32
    height: vertical ? box.height + 36 : 52
    radius: Theme.corner(Math.min(width, height) / 2)
    color: Theme.surf("island")
    border { width: 1; color: Theme.rim("island") }

    Grid {
        id: box

        anchors.centerIn: parent
        columns: root.vertical ? 1 : 99
        spacing: root.vertical ? 10 : 12
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
    }
}
