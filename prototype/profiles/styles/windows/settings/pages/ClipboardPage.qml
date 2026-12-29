// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// System > Clipboard. The history itself is the panel of Win + V
Page {
    id: root

    readonly property var past: root.services?.clipboard ?? null

    SwitchRow {
        page: root
        icon: "clipboard"
        enabled: Boolean(root.past?.available)
        title: root.tr("Clipboard history")
        sub: root.past?.available === false ? root.tr("The programs cliphist and wl-clipboard are missing") : root.tr("Save multiple items to the clipboard to use later. Press Win + V to view your clipboard history and paste from it")
        on: Boolean(root.past?.enabled && root.past?.available)
        onMoved: on => root.past.setEnabled(on)
    }
    LinkRow {
        page: root
        icon: "shared_desk"
        title: root.tr("Clipboard across your devices")
        sub: root.tr("Shared desk copies text and pictures to your other computers")
        onOpened: root.go(1057, -1)
    }
    LinkRow {
        page: root
        arrow: false
        icon: "delete"
        title: root.tr("Clear clipboard data")
        sub: root.tr("Clear everything in the history except pinned items")

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: Boolean(root.past?.available) && !root.past?.busy
            text: root.tr("Clear")
            onClicked: {
                if (enabled)
                    root.past.clear();
            }
        }
    }
    Label {
        page: root
        width: root.width
        topPadding: 8
        soft: true
        wrapMode: Text.Wrap
        text: root.tr("Up to 50 items, forgotten when you sign out; pinned items stay. What a password manager copies is never saved.")
    }
}
