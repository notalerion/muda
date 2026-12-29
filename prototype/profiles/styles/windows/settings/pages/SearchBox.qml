// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A text box with a magnifier
Field {
    id: root

    width: Math.min(320, root.page?.width ?? 320)
    input.anchors.rightMargin: 36

    SettingsIcon {
        parent: root.input.parent
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        size: 16
        color: root.page?.kit?.subfg ?? "#c5c5c5"
    }
}
