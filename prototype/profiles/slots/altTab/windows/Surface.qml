// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool panelActive: false
    property bool warmed: false
    property int pendingInitialStep: 1
    property bool pendingHoldAlt: false
    property string pendingActivateAddr: ""
    property bool pendingActivateMinimized: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-altTab-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: Boolean((cardLoader.item as CardWindow)?.backingWindowVisible)
    readonly property bool isFocusedScreen: {
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenName;
    }

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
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

    function commitAndActivate(addr: string, isMinimized: bool): void {
        root.pendingActivateAddr = addr;
        root.pendingActivateMinimized = isMinimized;
        root.open = false;
        root.panelActive = false;
        root.pendingHoldAlt = false;
        if (root.bus && root.bus.isOpen("altTab", root.screenName))
            root.bus.close("altTab", root.screenName);
        else if (root.bus && root.bus.isOpen("altTab", ""))
            root.bus.close("altTab", "");
        if (addr !== "")
            activateTimer.restart();
    }

    function closeSlot(): void {
        root.open = false;
        root.pendingHoldAlt = false;
        if (root.bus && root.bus.isOpen("altTab", root.screenName))
            root.bus.close("altTab", root.screenName);
        else if (root.bus && root.bus.isOpen("altTab", ""))
            root.bus.close("altTab", "");
        else
            root.panelActive = false;
    }

    Component.onCompleted: syncTheme()
    onTokensChanged: syncTheme()

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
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

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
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
                if (!root.warmed || cardLoader.status !== Loader.Ready) {
                    cardLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const view = (cardLoader.item as CardWindow)?.loadedView;
                if (view)
                    view.open(step, holdAlt);
            } else {
                if (!root.open && !root.panelActive)
                    return;
                root.open = false;
                root.pendingHoldAlt = false;
                const view = (cardLoader.item as CardWindow)?.loadedView;
                if (view)
                    view.close();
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
                    root.services.switcher.step(delta, holdAlt);
                } else if ((screenName !== "" || root.isFocusedScreen) && !root.anyScreenHasAltTabOpen()) {
                    root.pendingInitialStep = delta;
                    root.pendingHoldAlt = holdAlt;
                    root.bus.open("altTab", root.screenName);
                }
            } else if (topic === "altTab.commit") {
                if (root.open)
                    root.services.switcher.commit();
            } else if (topic === "altTab.cancel") {
                if (root.open)
                    root.closeSlot();
            }
        }
    }

    Connections {
        target: root.open ? root.services?.switcher ?? null : null

        function onPicked(address: string, minimized: bool): void {
            root.commitAndActivate(address, minimized);
        }
        function onDismissed(): void {
            root.closeSlot();
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.open = false;
                root.panelActive = false;
                root.closeSlot();
            }
        }
    }

    Timer {
        id: activateTimer

        interval: 30
        repeat: false
        onTriggered: {
            const addr = root.pendingActivateAddr;
            const isMin = root.pendingActivateMinimized;
            root.pendingActivateAddr = "";
            root.pendingActivateMinimized = false;
            if (addr === "" || !root.services?.wm)
                return;
            if (isMin)
                root.services.wm.restoreWindow(addr);
            else
                root.services.wm.focusWindow(addr);
        }
    }

    Backdrop {
        readonly property CardWindow card: cardLoader.item as CardWindow

        screen: root.screen
        bus: root.bus
        slot: "altTab"
        open: root.committed && root.open && root.panelActive
        panel: Qt.rect(Math.round((area.width - (card?.width ?? 0)) / 2), Math.round((area.height - (card?.height ?? 0)) / 2), card?.width ?? 0, card?.height ?? 0)
        onPressed: root.closeSlot()
    }

    Loader {
        id: cardLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: CardWindow {}
    }

    // qmllint disable uncreatable-type
    component CardWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: cardWin

        readonly property AltTabContent loadedView: panelContent

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0
        implicitWidth: Math.max(1, panelContent.cardWindowWidth)
        implicitHeight: Math.max(1, panelContent.cardWindowHeight)

        WlrLayershell.namespace: "muda-proto-altTab-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: (cardWin.visible && root.open) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        AltTabContent {
            id: panelContent

            anchors.fill: parent
            visible: root.panelActive
            services: root.services
            screenName: root.screenName
            panelVisible: root.panelActive
            availableWidth: root.screen ? root.screen.width : 1920
            availableHeight: root.screen ? root.screen.height : 1032
            initialStep: root.pendingInitialStep
            initialAltHeld: root.pendingHoldAlt

            onCloseRequested: root.closeSlot()
            onClosed: {
                if (!root.open)
                    root.panelActive = false;
            }
        }
    }
}
