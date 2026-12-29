// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A switch inside an Expander
InnerRow {
    id: root

    property bool on: false

    signal moved(on: bool)

    SwitchRow {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        width: 140
        drawCard: false
        on: root.on
        onMoved: on => root.moved(on)
    }
}
