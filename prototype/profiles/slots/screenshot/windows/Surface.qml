// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WScreenSnip.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property string openedScreenName: ""
    property var pendingAction: null
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        const focused = String(root.services?.wm?.focusedMonitor ?? "");
        return focused === "" || root.screenName === "" || root.screenName === focused;
    }

    function runPendingAction(): void {
        const fn = root.pendingAction;
        root.pendingAction = null;
        if (typeof fn === "function" && !Boolean(root.services?.session?.locked))
            fn();
    }

    function closeAllMonitors(): void {
        const opened = root.openedScreenName;
        root.openedScreenName = "";
        root.open = false;
        root.bus.close("screenshot", "");
        if (opened !== "")
            root.bus.close("screenshot", opened);
        if (root.screenName !== "" && root.screenName !== opened)
            root.bus.close("screenshot", root.screenName);
    }

    function closeAndRun(fn): void {
        root.pendingAction = fn;
        root.closeAllMonitors();
        if (!root.backingWindowVisible)
            unmapRunTimer.restart();
        else
            unmapFallbackTimer.restart();
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    onCommittedChanged: {
        if (!root.committed) {
            root.pendingAction = null;
            unmapRunTimer.stop();
            unmapFallbackTimer.stop();
            root.open = false;
        }
    }

    onBackingWindowVisibleChanged: {
        if (!root.backingWindowVisible && root.pendingAction !== null) {
            unmapFallbackTimer.stop();
            unmapRunTimer.restart();
        }
    }

    Timer {
        id: unmapRunTimer

        // The compositor fades the closed layer out for 200 ms; the picture must not show it
        interval: 260
        repeat: false
        onTriggered: root.runPendingAction()
    }

    Timer {
        id: unmapFallbackTimer

        interval: 500
        repeat: false
        onTriggered: root.runPendingAction()
    }

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-screenshot-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: !root.visible
        ? WlrKeyboardFocus.None
        : (root.isFocusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            Looks.sync(root.tokens, root.services, root.bus);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "screenshot")
                return;
            // Open or dismiss across all monitors together so a drag can start on any display.
            if (isOpen) {
                root.openedScreenName = screenName;
                root.open = true;
            } else {
                root.openedScreenName = "";
                root.open = false;
            }
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.pendingAction = null;
                unmapRunTimer.stop();
                unmapFallbackTimer.stop();
                if (root.open)
                    root.closeAllMonitors();
            }
        }
    }

    Loader {
        id: panelLoader

        anchors.fill: parent
        active: root.visible

        sourceComponent: WRegionSelectionPanel {
            services: root.services
            targetScreen: root.screen
            onCloseRequested: root.closeAllMonitors()
            onDeferredActionRequested: fn => root.closeAndRun(fn)
        }
    }
}
