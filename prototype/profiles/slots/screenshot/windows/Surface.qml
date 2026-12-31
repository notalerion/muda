// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WScreenSnip.qml), GPL-3.0.
import QtQuick
import qs.pieces
import "../../../styles/windows"

ScreenPanel {
    id: root

    slot: "screenshot"
    style: "windows"
    everywhere: true

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    content: WRegionSelectionPanel {
        services: root.services
        targetScreen: root.screen
        onCloseRequested: root.close()
        onDeferredActionRequested: action => root.closeAndRun(0, action)
    }
}
