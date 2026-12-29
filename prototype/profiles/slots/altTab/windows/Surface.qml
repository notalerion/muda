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
    property var mruStamps: ({})
    property int mruSeq: 0
    property string lastActiveAddress: ""
    property string pendingActivateAddr: ""
    property bool pendingActivateMinimized: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-altTab-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: cardWin.backingWindowVisible
    readonly property bool isFocusedScreen: {
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenName;
    }

    function recordFocusedAddress(addr: string): void {
        if (addr === "" || addr === root.lastActiveAddress)
            return;
        root.lastActiveAddress = addr;
        root.mruSeq += 1;
        const next = Object.assign({}, root.mruStamps);
        next[addr] = root.mruSeq;
        root.mruStamps = next;
    }

    function syncActiveToplevel(): void {
        if (root.open)
            return;
        const list = root.services?.wm?.toplevels ?? [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item && Boolean(item.activated)) {
                root.recordFocusedAddress(String(item.address ?? ""));
                return;
            }
        }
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
        if (addr !== "")
            root.recordFocusedAddress(addr);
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

    Component.onCompleted: {
        syncTheme();
        syncActiveToplevel();
    }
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
        target: root.services?.wm ?? null

        function onToplevelsChanged(): void {
            root.syncActiveToplevel();
        }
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
                if (!root.warmed || panelLoader.status !== Loader.Ready) {
                    panelLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const view = panelLoader.item as AltTabContent;
                if (view)
                    view.open(step, holdAlt);
            } else {
                if (!root.open && !root.panelActive)
                    return;
                root.open = false;
                root.pendingHoldAlt = false;
                if (panelLoader.item) {
                    const view = panelLoader.item as AltTabContent;
                    if (view)
                        view.close();
                    else
                        root.panelActive = false;
                } else {
                    root.panelActive = false;
                }
            }
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (screenName !== "" && screenName !== root.screenName)
                return;

            if (topic === "altTab.next" || topic === "altTab.prev") {
                const delta = topic === "altTab.prev" ? -1 : 1;
                const holdAlt = Boolean(payload?.holdAlt);
                if (root.open) {
                    const view = panelLoader.item as AltTabContent;
                    if (view)
                        view.stepSelection(delta, holdAlt);
                } else if ((screenName !== "" || root.isFocusedScreen) && !root.anyScreenHasAltTabOpen()) {
                    root.pendingInitialStep = delta;
                    root.pendingHoldAlt = holdAlt;
                    root.bus.open("altTab", root.screenName);
                }
            } else if (topic === "altTab.commit") {
                if (!root.open)
                    return;
                const view = panelLoader.item as AltTabContent;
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

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: backdropWin

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        // Not where the panel is: which of the two windows lies on top is up to the compositor
        mask: Region {
            width: backdropWin.width
            height: backdropWin.height

            Region {
                x: Math.round((backdropWin.width - cardWin.width) / 2)
                y: Math.round((backdropWin.height - cardWin.height) / 2)
                width: cardWin.width
                height: cardWin.height
                intersection: Intersection.Subtract
            }
        }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-proto-altTab-backdrop-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeSlot()
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: cardWin

        readonly property AltTabContent loadedView: panelLoader.item as AltTabContent

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0
        implicitWidth: Math.max(1, cardWin.loadedView ? cardWin.loadedView.cardWindowWidth : 332)
        implicitHeight: Math.max(1, cardWin.loadedView ? cardWin.loadedView.cardWindowHeight : 140)

        WlrLayershell.namespace: "muda-proto-altTab-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: (cardWin.visible && root.open) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Loader {
            id: panelLoader

            anchors.fill: parent
            asynchronous: !root.panelActive
            active: root.committed && (root.warmed || root.panelActive)
            visible: root.panelActive

            sourceComponent: AltTabContent {
                services: root.services
                screenName: root.screenName
                panelVisible: root.panelActive
                availableWidth: backdropWin.width > 0 ? backdropWin.width : (root.screen ? root.screen.width : 1920)
                availableHeight: backdropWin.height > 0 ? backdropWin.height : (root.screen ? root.screen.height : 1032)
                initialStep: root.pendingInitialStep
                initialAltHeld: root.pendingHoldAlt
                mruStamps: root.mruStamps

                onCommitWindowRequested: (addr, isMin) => root.commitAndActivate(addr, isMin)
                onCloseRequested: root.closeSlot()
                onClosed: {
                    if (!root.open)
                        root.panelActive = false;
                }
            }
        }
    }
}
