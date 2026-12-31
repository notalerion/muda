// SPDX-License-Identifier: GPL-3.0-or-later
// CalPanel.qml is what the clock opens, built only on the screen where it is used (PanelLife). Island.qml is what arrives
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing"

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool warmed: false
    property bool quick: false

    readonly property CalPanel panel: panelLoader.item as CalPanel
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-notifications-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: root.committed && root.open
    readonly property bool backingWindowVisible: root.panel?.backingWindowVisible ?? false

    Component.onCompleted: root.open = Boolean(root.bus?.isOpen("notifications", root.screenName))

    PanelLife {
        bus: root.bus
        slot: "notifications"
        screenName: root.screenName
        committed: root.committed
        built: root.warmed
        showing: root.visible
        content: panelLoader.item
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "notifications" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
            if (slot === "quickSettings" && (screenName === "" || screenName === root.screenName))
                root.quick = isOpen;
        }
    }

    LazyLoader {
        id: panelLoader

        active: root.committed && (root.warmed || root.open)

        CalPanel {
            screen: root.screen
            tokens: root.tokens
            services: root.services
            bus: root.bus
            committed: root.committed
            open: root.open
        }
    }

    Island {
        screen: root.screen
        tokens: root.tokens
        services: root.services
        allowed: root.committed && !root.open && !root.quick && !root.services.session?.locked && !root.services.notifications?.muted && (root.services.displays?.shows(root.screenName) ?? true)
    }
}
