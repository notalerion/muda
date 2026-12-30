// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Alt+Tab window switcher surface.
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

    property bool open: false
    property bool panelActive: false
    property bool warmed: false
    property int pendingInitialStep: 1
    property bool pendingHoldAlt: false
    property string pendingFocusAddr: ""
    property bool pendingFocusMin: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-altTab-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)
    readonly property bool isFocusedScreen: {
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenName;
    }

    function anyScreenHasAltTabOpen(): bool {
        const map = root.bus?.openByScreen;
        if (!map || typeof map !== "object")
            return false;
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; i++) {
            if (map[keys[i]] === "altTab")
                return true;
        }
        return false;
    }

    function closeSlot(): void {
        root.open = false;
        root.pendingHoldAlt = false;
        if (root.bus && root.bus.isOpen("altTab", root.screenName))
            root.bus.close("altTab", root.screenName);
        else if (root.bus && root.bus.isOpen("altTab", ""))
            root.bus.close("altTab", "");
        else if (winLoader.item)
            (winLoader.item as AltTabWindow)?.requestClose();
        else
            root.panelActive = false;
    }

    function runPendingFocus(): void {
        const addr = root.pendingFocusAddr;
        const wasMin = root.pendingFocusMin;
        root.pendingFocusAddr = "";
        root.pendingFocusMin = false;
        if (addr === "" || Boolean(root.services?.session?.locked))
            return;
        if (wasMin)
            root.services?.wm?.restoreWindow(addr);
        else
            root.services?.wm?.focusWindow(addr);
    }

    function activateAndClose(addr: string, minimized: bool): void {
        root.pendingFocusAddr = addr;
        root.pendingFocusMin = minimized;
        root.open = false;
        root.panelActive = false;
        root.pendingHoldAlt = false;
        if (root.bus && root.bus.isOpen("altTab", root.screenName))
            root.bus.close("altTab", root.screenName);
        else if (root.bus && root.bus.isOpen("altTab", ""))
            root.bus.close("altTab", "");
        if (!root.backingWindowVisible)
            focusUnmapTimer.restart();
        else
            focusFallbackTimer.restart();
    }

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
            root.pendingHoldAlt = false;
            root.pendingFocusAddr = "";
            focusUnmapTimer.stop();
            focusFallbackTimer.stop();
        }
    }

    PanelLife {
        bus: root.bus
        slot: "altTab"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    onBackingWindowVisibleChanged: {
        if (!root.backingWindowVisible && root.pendingFocusAddr !== "") {
            focusFallbackTimer.stop();
            focusUnmapTimer.restart();
        }
    }

    Timer {
        id: focusUnmapTimer

        interval: 25
        repeat: false
        onTriggered: root.runPendingFocus()
    }

    Timer {
        id: focusFallbackTimer

        interval: 150
        repeat: false
        onTriggered: root.runPendingFocus()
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
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "altTab")
                return;
            if (screenName !== "" && screenName !== root.screenName)
                return;

            if (isOpen) {
                if (screenName === "" && !root.isFocusedScreen)
                    return;
                const step = root.pendingInitialStep;
                const holdAlt = root.pendingHoldAlt;
                root.pendingInitialStep = 1;
                root.pendingHoldAlt = false;
                root.open = true;
                const wasReady = winLoader.status === Loader.Ready;
                root.panelActive = true; // before the window is built: it opens itself then
                if (!root.warmed || !wasReady) {
                    root.pendingInitialStep = step;
                    root.pendingHoldAlt = holdAlt;
                    winLoader.asynchronous = false;
                    root.warmed = true;
                }
                if (wasReady)
                    (winLoader.item as AltTabWindow)?.requestOpen(step, holdAlt);
            } else {
                if (!root.open && !root.panelActive)
                    return;
                root.open = false;
                root.pendingHoldAlt = false;
                if (winLoader.item)
                    (winLoader.item as AltTabWindow)?.requestClose();
                else
                    root.panelActive = false;
            }
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (screenName !== "" && screenName !== root.screenName)
                return;

            if (topic === "altTab.next" || topic === "altTab.prev") {
                const delta = topic === "altTab.prev" ? -1 : 1;
                const holdAlt = Boolean(payload?.holdAlt);
                if (root.open) {
                    (winLoader.item as AltTabWindow)?.view?.stepSelection(delta, holdAlt);
                } else if ((screenName !== "" || root.isFocusedScreen) && !root.anyScreenHasAltTabOpen()) {
                    root.pendingInitialStep = delta;
                    root.pendingHoldAlt = holdAlt;
                    root.bus.open("altTab", root.screenName);
                }
            } else if (topic === "altTab.commit") {
                if (!root.open)
                    return;
                const view = (winLoader.item as AltTabWindow)?.view;
                if (view)
                    view.commitSelection();
                else
                    root.closeSlot();
            } else if (topic === "altTab.cancel") {
                if (root.open)
                    root.closeSlot();
            }
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.open = false;
                root.panelActive = false;
                root.pendingFocusAddr = "";
                focusUnmapTimer.stop();
                focusFallbackTimer.stop();
                root.closeSlot();
            }
        }
    }

    Loader {
        id: winLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: AltTabWindow {}
    }

    // qmllint disable uncreatable-type
    component AltTabWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        readonly property alias view: altTabView

        function requestOpen(step: int, holdAlt: bool): void {
            altTabView.open(step, holdAlt);
        }

        function requestClose(): void {
            altTabView.close();
        }

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: root.surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: root.committed && root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        AltTabContent {
            id: altTabView

            anchors.fill: parent
            visible: root.panelActive
            services: root.services
            theme: glyphTheme
            screenName: root.screenName
            panelVisible: root.panelActive
            initialStep: root.pendingInitialStep
            initialAltHeld: root.pendingHoldAlt

            onActivateWindowRequested: (addr, minimized) => root.activateAndClose(addr, minimized)
            onCloseRequested: root.closeSlot()
            onClosed: {
                if (!root.open)
                    root.panelActive = false;
            }
        }
    }
}
