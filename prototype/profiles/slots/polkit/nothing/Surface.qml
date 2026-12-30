// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph permission prompt UI only: the engine owns the single PolkitAgent.
// Shows dialog and holds Exclusive keyboard strictly on one target monitor.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool busOpen: false
    property string lockedScreenName: ""

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property bool polkitActive: Boolean(root.services?.polkit?.active)
    readonly property bool sessionLocked: Boolean(root.services?.session?.locked)
    readonly property bool shouldShow: root.committed && !root.sessionLocked && (root.polkitActive || root.busOpen)

    function pickDialogScreen(): string {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return "";
        const focused = String(root.services?.wm?.focusedMonitor ?? "");
        if (focused !== "") {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === focused)
                    return focused;
            }
        }
        return root.services?.displays?.main || screens[0].name;
    }

    function ensureValidDialogScreen(): void {
        if (!root.shouldShow)
            return;
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            root.lockedScreenName = "";
            return;
        }
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === root.lockedScreenName)
                return;
        }
        root.lockedScreenName = root.pickDialogScreen();
    }

    function dismiss(): void {
        if (root.services?.polkit && typeof root.services.polkit.cancel === "function")
            root.services.polkit.cancel();
        if (root.busOpen) {
            root.busOpen = false;
            root.bus.close("polkit", "");
        }
    }

    // Shown after the screen is chosen; it stays until its fade has ended
    property bool open: false
    property bool leaving: false

    function sync(): void {
        if (root.open === root.shouldShow)
            return;
        if (root.shouldShow)
            root.lockedScreenName = root.pickDialogScreen();
        root.leaving = !root.shouldShow;
        root.open = root.shouldShow;
        if (root.leaving)
            gone.restart();
        else
            gone.stop();
    }

    Component.onCompleted: {
        Motion.services = root.services;
        root.sync();
    }
    onShouldShowChanged: root.sync()

    Timer {
        id: gone

        interval: Motion.panelOut + 50
        onTriggered: root.leaving = false
    }

    onCommittedChanged: {
        if (!root.committed)
            root.busOpen = false;
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            root.ensureValidDialogScreen();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "polkit")
                root.busOpen = isOpen;
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked && root.busOpen) {
                root.busOpen = false;
                root.bus.close("polkit", "");
            }
        }
    }

    Loader {
        id: overlayLoader

        active: root.open || root.leaving

        sourceComponent: Variants {
            model: Quickshell.screens

            // qmllint disable uncreatable-type
            delegate: PanelWindow {
                // qmllint enable uncreatable-type
                id: win

                required property ShellScreen modelData
                readonly property bool isTargetScreen: root.lockedScreenName === "" || modelData.name === root.lockedScreenName

                // The motion begins with a window that is on the screen
                property bool ready: false

                screen: modelData
                color: "transparent"

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                WlrLayershell.namespace: "muda-proto-polkit-nothing"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.keyboardFocus: win.isTargetScreen && root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                FrameAnimation {
                    running: !win.ready && win.backingWindowVisible
                    onTriggered: {
                        if (currentFrame >= 2)
                            win.ready = true;
                    }
                }

                NothingPolkitContent {
                    anchors.fill: parent
                    shown: root.open && win.ready
                    services: root.services
                    theme: glyphTheme
                    showDialogHere: win.isTargetScreen
                    onDismissRequested: root.dismiss()
                }
            }
        }
    }
}
