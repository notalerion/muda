// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A card with one button at the right
LinkRow {
    id: root

    property string button: ""
    property bool ready: true

    signal pressed

    arrow: false
    onOpened: {
        if (root.button !== "" && root.ready)
            root.pressed();
    }

    PushButton {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        visible: root.button !== ""
        enabled: root.ready
        text: root.button
        onClicked: {
            if (enabled)
                root.pressed();
        }
    }
}
