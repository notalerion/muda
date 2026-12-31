// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/{screenshot,recorder}, where each style had its own
// A panel over the whole screen without a look: when it opens and closes, on which screens, who has the keyboard, and what is done
// once it is out of the picture. The style draws `content`, which is there only while the window is.
// `lingers`: the content moves out by itself when `open` goes, and says gone() at the end.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    required property string slot
    required property string style
    required property Component content
    property bool everywhere: false
    property bool lingers: false

    property bool open: false
    property bool alive: false
    property var action: null
    property real wait: 0

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: `muda-proto-${root.slot}-${root.style}`
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool usable: root.committed && root.services?.session?.locked !== true
    readonly property bool visible: root.committed && root.alive
    readonly property bool backingWindowVisible: Boolean((windowLoader.item as PanelWindow)?.backingWindowVisible)
    readonly property bool pointed: ["", root.screenName].includes(String(root.services?.wm?.focusedMonitor ?? ""))

    signal opened

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function close(): void {
        for (const name of root.everywhere ? ["", ...Quickshell.screens.map(s => s.name)] : [root.screenName])
            root.bus.close(root.slot, name);
    }

    function gone(): void {
        if (!root.open)
            root.alive = false;
    }

    // The window goes at once, or it would be in the picture
    function closeAndRun(seconds: real, action: var): void {
        root.action = action;
        root.wait = seconds;
        root.alive = false;
        root.close();
        if (!root.backingWindowVisible)
            unmapped.restart();
    }

    function forget(): void {
        root.action = null;
        unmapped.stop();
    }

    onBackingWindowVisibleChanged: {
        if (!root.backingWindowVisible && root.action)
            unmapped.restart();
    }
    onUsableChanged: {
        if (root.usable)
            return;
        root.forget();
        root.alive = false;
        if (root.open)
            root.close();
    }

    Timer {
        id: unmapped

        // The compositor draws a few pictures more until the window is really away
        interval: 50 + root.wait * 1000
        onTriggered: {
            const action = root.action;
            root.action = null;
            action?.();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== root.slot || !(root.everywhere || screenName === "" || screenName === root.screenName))
                return;
            if (isOpen && !root.usable) {
                if (root.committed)
                    root.close();
                return;
            }
            root.open = isOpen;
            if (isOpen) {
                root.forget();
                root.alive = true;
                root.opened();
            } else if (!root.lingers) {
                root.alive = false;
            }
        }
    }

    LazyLoader {
        id: windowLoader

        active: root.visible

        // qmllint disable uncreatable-type
        component: PanelWindow {
            // qmllint enable uncreatable-type
            screen: root.screen
            color: "transparent"

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: !root.open ? WlrKeyboardFocus.None : !root.everywhere || root.pointed ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Loader {
                anchors.fill: parent
                focus: true
                sourceComponent: root.content
            }
        }
    }
}
