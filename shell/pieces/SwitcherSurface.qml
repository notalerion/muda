// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/altTab, where each style had its own
// Alt+Tab without a look: when it opens, for which screen, and the window that is taken once the panel has let go of the keyboard.
// `panel` is a SwitcherWindow with the picture of the style in it. services.switcher holds the list.
import QtQuick
import Quickshell

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    required property Component panel

    property bool open: false
    property bool panelActive: false
    property bool warmed: false
    property int nextStep: 1
    property bool nextHoldsAlt: false
    property var picked: null // { address, minimized }

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    property string surfaceNamespace: ""
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: Boolean(loader.item?.backingWindowVisible)
    readonly property SwitcherContent view: loader.item?.view ?? null
    readonly property bool isFocusedScreen: ["", root.screenName].includes(String(root.services?.wm?.focusedMonitor ?? ""))

    function openSomewhere(): bool {
        return Object.values(root.bus.openByScreen ?? {}).includes("altTab");
    }

    // false: the bus did not have it open
    function closeOnBus(): bool {
        const name = [root.screenName, ""].find(n => root.bus.isOpen("altTab", n));
        if (name !== undefined)
            root.bus.close("altTab", name);
        return name !== undefined;
    }

    function vanish(): void {
        root.open = false;
        root.panelActive = false;
        root.nextHoldsAlt = false;
    }

    function forget(): void {
        root.vanish();
        root.picked = null;
        focusSoon.stop();
        focusAnyway.stop();
    }

    function closeSlot(): void {
        root.open = false;
        root.nextHoldsAlt = false;
        if (!root.closeOnBus())
            root.leave();
    }

    function leave(): void {
        if (root.view)
            root.view.close();
        else
            root.panelActive = false;
    }

    function leftScreen(): void {
        if (!root.open)
            root.panelActive = false;
    }

    function focusPicked(): void {
        const it = root.picked;
        root.picked = null;
        if (!it || it.address === "" || root.services.session.locked)
            return;
        if (it.minimized)
            root.services.wm.restoreWindow(it.address);
        else
            root.services.wm.focusWindow(it.address);
    }

    onCommittedChanged: {
        if (!root.committed)
            root.forget();
    }
    onBackingWindowVisibleChanged: {
        if (!root.backingWindowVisible && root.picked) {
            focusAnyway.stop();
            focusSoon.restart();
        }
    }

    PanelKeeper {
        bus: root.bus
        slot: "altTab"
        screenName: root.screenName
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Timer {
        id: focusSoon

        interval: 25
        onTriggered: root.focusPicked()
    }

    Timer {
        id: focusAnyway

        interval: 150
        onTriggered: root.focusPicked()
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "altTab" || (screenName !== "" && screenName !== root.screenName))
                return;
            if (!isOpen) {
                if (!root.open && !root.panelActive)
                    return;
                root.open = false;
                root.nextHoldsAlt = false;
                root.leave();
                return;
            }
            if (screenName === "" && !root.isFocusedScreen)
                return;
            const step = root.nextStep;
            const holdsAlt = root.nextHoldsAlt;
            root.nextStep = 1;
            root.nextHoldsAlt = false;
            root.open = true;
            if (loader.status !== Loader.Ready) {
                loader.asynchronous = false;
                root.warmed = true;
            }
            root.panelActive = true;
            root.view?.open(step, holdsAlt);
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (screenName !== "" && screenName !== root.screenName)
                return;
            if (topic === "altTab.next" || topic === "altTab.prev") {
                const step = topic === "altTab.prev" ? -1 : 1;
                const holdsAlt = Boolean(payload?.holdAlt);
                if (root.open) {
                    root.services.switcher.step(step, holdsAlt);
                } else if ((screenName !== "" || root.isFocusedScreen) && !root.openSomewhere()) {
                    root.nextStep = step;
                    root.nextHoldsAlt = holdsAlt;
                    root.bus.open("altTab", root.screenName);
                }
            } else if (topic === "altTab.commit" && root.open) {
                root.services.switcher.commit();
            } else if (topic === "altTab.cancel" && root.open) {
                root.closeSlot();
            }
        }
    }

    Connections {
        target: root.open ? root.services?.switcher ?? null : null

        function onPicked(address: string, minimized: bool): void {
            root.picked = { address: address, minimized: minimized };
            root.vanish();
            root.closeOnBus();
            (root.backingWindowVisible ? focusAnyway : focusSoon).restart();
        }

        function onDismissed(): void {
            root.closeSlot();
        }
    }

    Loader {
        id: loader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: root.panel
    }
}
