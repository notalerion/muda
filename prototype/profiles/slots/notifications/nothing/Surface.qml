// SPDX-License-Identifier: GPL-3.0-or-later
// CalPanel.qml is what the clock opens. Island.qml is what arrives
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    property bool quick: false

    slot: "notifications"

    view: CalPanel {
        screen: root.screen
        services: root.services
        open: root.open
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "quickSettings" && (screenName === "" || screenName === root.screenName))
                root.quick = isOpen;
        }
    }

    Island {
        onAllWanted: root.bus.open("notifications", root.screenName)
        screen: root.screen
        tokens: root.tokens
        services: root.services
        allowed: root.committed && !root.open && !root.quick
    }
}
