// SPDX-License-Identifier: GPL-3.0-only
// When a panel is built and when it is let go. Every screen has its own part, but only one
// copy of the content stays in memory: the one on the screen where the panel was used last.
import QtQuick
import Quickshell

Scope {
    id: root

    required property var bus
    required property string slot
    required property string screenName
    required property bool committed
    required property bool built
    required property bool showing
    // The services, to find the screen in use. Only needed with keep
    property var services: null
    // Built ahead and never let go on the screen where it was used last
    property bool keep: false
    property int delay: 450
    property var content: null

    // Empty until the panel was opened somewhere
    property string lastScreen: ""
    readonly property bool home: root.screenName === (root.lastScreen || root.firstScreen)
    property string firstScreen: ""
    property bool soon: false

    signal build()
    signal release()

    onShowingChanged: {
        if (root.showing && !root.built)
            root.build();
    }

    function hasWords(item: var): bool {
        if (!item || item.visible === false || item.opacity < 0.05)
            return false;
        if (typeof item.text === "string" && item.text !== "" && item.width > 0 && item.height > 0)
            return true;
        return Array.from(item.children ?? []).some(root.hasWords);
    }

    Timer {
        interval: 1500
        running: root.showing && root.committed
        onTriggered: {
            if (!root.hasWords(root.content?.contentItem ?? root.content))
                console.warn(`[panels] ${root.slot} opened empty`);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (isOpen && slot === root.slot && screenName !== "")
                root.lastScreen = screenName;
        }

        // The pointer rests on the button of this panel: built before the click comes
        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic === "slot.soon" && payload?.slot === root.slot && screenName === root.screenName)
                root.soon = Boolean(payload.soon);
        }
    }

    Timer {
        interval: 60 // not for a pointer that only passes by
        running: root.soon && root.committed && !root.built
        onTriggered: root.build()
    }

    Timer {
        interval: root.delay
        running: root.keep && root.committed && !root.built && !root.showing
        onTriggered: {
            const focused = String(root.services?.wm?.focusedMonitor ?? "");
            root.firstScreen = focused !== "" ? focused : (root.services?.displays?.main || Quickshell.screens[0]?.name || "");
            if (root.home)
                root.build();
        }
    }

    // Closed panels keep their memory until this
    Timer {
        interval: 20000
        running: root.built && !root.showing && !(root.keep && root.home)
        onTriggered: root.release()
    }
}
