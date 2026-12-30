// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph screenshot & screen-record overlay surface: spans all monitors,
// unmaps cleanly before invoking services.capture.* so the overlay is never captured.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property string openedScreenName: ""
    property var pendingAction: null

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-screenshot-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)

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

        interval: 50
        repeat: false
        onTriggered: root.runPendingAction()
    }

    Timer {
        id: unmapFallbackTimer

        interval: 250
        repeat: false
        onTriggered: root.runPendingAction()
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "screenshot")
                return;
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
        id: winLoader

        active: root.committed && root.open

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            screen: root.screen
            visible: root.committed && root.open
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: win.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            NothingRegionSelection {
                anchors.fill: parent
                services: root.services
                theme: glyphTheme
                targetScreen: root.screen
                onCloseRequested: root.closeAllMonitors()
                onDeferredActionRequested: fn => root.closeAndRun(fn)
            }
        }
    }
}
