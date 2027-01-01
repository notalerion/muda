// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at WindowPicture.qml, which knows windows only
// What a program would see of one entry of services.share: a window or a whole screen
import QtQuick
import Quickshell.Wayland

Item {
    id: root

    required property var share
    required property var entry
    readonly property bool hasContent: window.hasContent || screen.hasContent

    WindowPicture {
        id: window

        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        visible: root.entry.kind === "window"
        window: root.entry.kind === "window" ? root.share.windowOf(root.entry) : null
    }

    ScreencopyView {
        id: screen

        anchors.centerIn: parent
        captureSource: root.entry.kind === "screen" ? root.share.screenOf(root.entry) : null
        live: false
        constraintSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
    }
}
