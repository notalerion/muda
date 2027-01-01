// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/{taskView,altTab}, where each style had its own
// What a window shows, for as long as it is looked at. Without `hasContent` the style draws its icon there: also when
// the window got another size out of sight (`pictured` is false), its program has drawn nothing for that size yet.
import QtQuick
import Quickshell.Wayland

Loader {
    id: root

    required property var window
    property bool shown: true
    property bool live: false
    readonly property bool hasContent: Boolean((root.item as ScreencopyView)?.hasContent)

    active: root.shown && root.visible && Boolean(root.window?.wayland) && root.window.pictured !== false

    sourceComponent: ScreencopyView {
        captureSource: root.window?.wayland ?? null
        live: root.live && root.shown && root.visible
        constraintSize: Qt.size(Math.max(1, Math.round(root.width)), Math.max(1, Math.round(root.height)))
    }
}
