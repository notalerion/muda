// SPDX-License-Identifier: GPL-3.0-or-later
// The panel itself is QuickPanel.qml. It is built only on the screen where it is used, see PanelLife.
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

    readonly property QuickPanel panel: panelLoader.item as QuickPanel
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-quickSettings-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: root.committed && root.open
    readonly property bool backingWindowVisible: root.panel?.backingWindowVisible ?? false

    Component.onCompleted: root.open = Boolean(root.bus?.isOpen("quickSettings", root.screenName))

    PanelLife {
        bus: root.bus
        slot: "quickSettings"
        screenName: root.screenName
        committed: root.committed
        built: root.warmed
        showing: root.visible
        services: root.services
        keep: true
        content: panelLoader.item
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "quickSettings" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }
    }

    LazyLoader {
        id: panelLoader

        active: root.committed && (root.warmed || root.open)

        QuickPanel {
            screen: root.screen
            tokens: root.tokens
            services: root.services
            bus: root.bus
            committed: root.committed
            open: root.open
        }
    }
}
