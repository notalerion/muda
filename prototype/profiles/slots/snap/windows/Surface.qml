// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 snap preview overlay and snap layout picker slot.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

Scope {
    id: root

    required property var screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-snap-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property bool backingWindowVisible: Boolean((pickerWinLoader.item as PanelWindow)?.visible || (previewWinLoader.item as PanelWindow)?.visible)
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenName;
    }

    property bool pickerOpen: false
    property bool warmed: false
    property string draggedWindow: ""
    property point dragAt
    readonly property bool dragging: root.draggedWindow !== ""
    readonly property bool shown: root.pickerOpen || root.dragging
    readonly property int opensAt: 1
    readonly property int staysWithin: 48
    property bool previewActive: false
    property real previewX: 0
    property real previewY: 0
    property real previewW: 0
    property real previewH: 0

    property SnapLayoutPicker dragCard: null
    property var rest: null // { x, y, address } while the pointer rests on a maximize button
    property var assist: null // { x, y, w, h, windows } while the free part offers the other windows

    readonly property string activeWindowTitle: {
        if (!root.pickerOpen)
            return "";
        const list = root.services?.wm?.toplevels ?? [];
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (w && w.activated && (w.monitor === "" || w.monitor === root.screenName))
                return String(root.services.apps?.formatTitle?.(w.appId, w.title) || w.title || w.appId || "");
        }
        return "";
    }

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    function closePicker(): void {
        root.pickerOpen = false;
        if (root.bus && root.bus.isOpen("snap", root.screenName))
            root.bus.close("snap", root.screenName);
        else if (root.bus && root.bus.isOpen("snap", ""))
            root.bus.close("snap", "");
    }

    function dragOver(at: var): void {
        const options = root.services?.multitasking;
        if (options && !(options.get("snap") && options.get("snapBar")))
            return;
        const card = root.dragCard;
        const near = at.y <= root.opensAt || (root.dragging && card !== null
            && at.y <= card.y + card.height + root.staysWithin && Math.abs(at.x - card.x - card.width / 2) <= card.width / 2 + root.staysWithin);
        root.dragAt = Qt.point(at.x, at.y);
        root.draggedWindow = near ? at.address : "";
    }

    function dragDone(drop: bool): void {
        const zone = root.dragCard?.hoveredZone ?? "";
        const address = root.draggedWindow;
        root.draggedWindow = "";
        if (drop && address !== "" && zone !== "")
            root.services?.wm?.snapWindow?.(address, zone);
    }

    function applyZone(zone: string): void {
        if (!zone)
            return;
        if (root.services?.wm && typeof root.services.wm.snapWindow === "function")
            root.services.wm.snapWindow("", zone);
        else if (root.bus)
            root.bus.emit("snap.apply", root.screenName, { zone: zone });
        root.closePicker();
    }

    function previewBoxForZone(zone: string, w: real, h: real): var {
        const g = 6;
        const innerW = Math.max(1, w - 2 * g);
        const innerH = Math.max(1, h - 2 * g);
        const halfW = Math.round((innerW - g) / 2);
        const restW = Math.max(1, innerW - halfW - g);
        const halfH = Math.round((innerH - g) / 2);
        const restH = Math.max(1, innerH - halfH - g);
        const rx = g + halfW + g;
        const by = g + halfH + g;
        if (zone === "maximize")
            return { x: g, y: g, w: innerW, h: innerH };
        if (zone === "left")
            return { x: g, y: g, w: halfW, h: innerH };
        if (zone === "right")
            return { x: rx, y: g, w: restW, h: innerH };
        if (zone === "top")
            return { x: g, y: g, w: innerW, h: halfH };
        if (zone === "bottom")
            return { x: g, y: by, w: innerW, h: restH };
        if (zone === "top-left")
            return { x: g, y: g, w: halfW, h: halfH };
        if (zone === "top-right")
            return { x: rx, y: g, w: restW, h: halfH };
        if (zone === "bottom-left")
            return { x: g, y: by, w: halfW, h: restH };
        if (zone === "bottom-right")
            return { x: rx, y: by, w: restW, h: restH };
        if (zone === "left-65" || zone === "right-35") {
            const w1 = Math.round((innerW - g) * 0.65);
            return zone === "left-65"
                ? { x: g, y: g, w: w1, h: innerH }
                : { x: g + w1 + g, y: g, w: Math.max(1, innerW - w1 - g), h: innerH };
        }
        if (zone === "third-left" || zone === "third-center" || zone === "third-right") {
            const w1 = Math.round((innerW - 2 * g) / 3);
            const w2 = Math.round((innerW - 2 * g - w1) / 2);
            const w3 = Math.max(1, innerW - 2 * g - w1 - w2);
            if (zone === "third-left")
                return { x: g, y: g, w: w1, h: innerH };
            if (zone === "third-center")
                return { x: g + w1 + g, y: g, w: w2, h: innerH };
            return { x: g + w1 + g + w2 + g, y: g, w: w3, h: innerH };
        }
        if (zone === "quarter-25-left" || zone === "center-50" || zone === "quarter-25-right") {
            const w1 = Math.round((innerW - 2 * g) * 0.25);
            const w2 = Math.round((innerW - 2 * g) * 0.50);
            const w3 = Math.max(1, innerW - 2 * g - w1 - w2);
            if (zone === "quarter-25-left")
                return { x: g, y: g, w: w1, h: innerH };
            if (zone === "center-50")
                return { x: g + w1 + g, y: g, w: w2, h: innerH };
            return { x: g + w1 + g + w2 + g, y: g, w: w3, h: innerH };
        }
        if (zone === "top-65" || zone === "bottom-35") {
            const h1 = Math.round((innerH - g) * 0.65);
            return zone === "top-65"
                ? { x: g, y: g, w: innerW, h: h1 }
                : { x: g, y: g + h1 + g, w: innerW, h: Math.max(1, innerH - h1 - g) };
        }
        if (zone === "vthird-top" || zone === "vthird-middle" || zone === "vthird-bottom") {
            const h1 = Math.round((innerH - 2 * g) / 3);
            const h2 = Math.round((innerH - 2 * g - h1) / 2);
            const h3 = Math.max(1, innerH - 2 * g - h1 - h2);
            if (zone === "vthird-top")
                return { x: g, y: g, w: innerW, h: h1 };
            if (zone === "vthird-middle")
                return { x: g, y: g + h1 + g, w: innerW, h: h2 };
            return { x: g, y: g + h1 + g + h2 + g, w: innerW, h: h3 };
        }
        return null;
    }

    Component.onCompleted: {
        root.syncTheme();
        if (root.bus && root.bus.isOpen("snap", root.screenName))
            root.pickerOpen = true;
    }
    onTokensChanged: root.syncTheme()

    onCommittedChanged: {
        if (!root.committed) {
            root.pickerOpen = false;
            root.previewActive = false;
            root.assist = null;
            root.rest = null;
            root.draggedWindow = "";
        }
    }

    PanelLife {
        bus: root.bus
        slot: "snap"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.pickerOpen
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
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.pickerOpen = false;
                root.previewActive = false;
                root.assist = null;
                root.rest = null;
                root.closePicker();
            }
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "snap")
                return;
            if (screenName !== "" && screenName !== root.screenName)
                return;
            if (screenName === "" && !root.isFocusedScreen)
                return;
            // Settings > Multitasking
            const options = root.services?.multitasking;
            if (isOpen && options && !(options.get("snap") && options.get("snapLayouts"))) {
                root.closePicker();
                return;
            }
            root.pickerOpen = isOpen;
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic.startsWith("window.menu ")) {
                if (!root.committed || !root.screen)
                    return;
                const req = topic.slice("window.menu ".length);
                const parts = req.split(",");
                const lx = Number(parts[1]) - root.screen.x;
                const ly = Number(parts[2]) - root.screen.y;
                if (parts.length === 4 && lx >= 0 && ly >= 0 && lx < root.screen.width && ly < root.screen.height) {
                    titleMenuLoader.active = true;
                    (titleMenuLoader.item as TitleBarMenu)?.show(req);
                }
                return;
            }
            if (topic === "snap.layouts") {
                if (payload.address && screenName === root.screenName)
                    root.dragOver(payload);
                else if (root.dragging)
                    root.dragDone(Boolean(payload.drop));
                return;
            }
            if (topic === "snap.rest") {
                if (payload.address)
                    root.rest = screenName === root.screenName ? payload : null;
                else
                    (restLoader.item as SnapRest)?.leave(payload.now);
                return;
            }
            if (topic === "snap.assist") {
                root.assist = screenName === root.screenName ? payload : null;
                return;
            }
            if (topic !== "snap.preview")
                return;
            if (payload?.clear || !payload?.zone) {
                root.previewActive = false;
                return;
            }
            if (screenName !== "" && screenName !== root.screenName) {
                root.previewActive = false;
                return;
            }
            root.previewX = Number(payload.x ?? 0);
            root.previewY = Number(payload.y ?? 0);
            root.previewW = Number(payload.w ?? 0);
            root.previewH = Number(payload.h ?? 0);
            root.previewActive = root.previewW > 0 && root.previewH > 0;
        }
    }

    // Click-through live drag snap preview overlay (unloaded at idle).
    Loader {
        id: previewWinLoader

        active: root.committed && root.previewActive

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            screen: root.screen
            visible: root.committed && root.previewActive
            color: "transparent"
            exclusiveZone: 0

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "muda-proto-snap-preview-windows"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            mask: Region {}

            SnapPreview {
                anchors.fill: parent
                active: root.previewActive
                targetX: root.previewX
                targetY: root.previewY
                targetW: root.previewW
                targetH: root.previewH
            }
        }
    }

    Loader {
        active: root.committed && root.assist !== null

        sourceComponent: SnapAssist {
            screen: root.screen
            services: root.services
            place: root.assist
        }
    }

    Loader {
        id: restLoader

        active: root.committed && root.rest !== null

        sourceComponent: SnapRest {
            screen: root.screen
            services: root.services
            place: root.rest
            onDone: root.rest = null
        }
    }

    Loader {
        id: titleMenuLoader

        active: false

        sourceComponent: TitleBarMenu {
            screen: root.screen
            services: root.services
            bus: root.bus
            onDismissed: titleMenuLoader.active = false
        }
    }

    // Interactive Windows 11 Snap Layout Picker flyout (Super+Z / bus.toggle("snap")).
    Loader {
        id: pickerWinLoader

        asynchronous: !root.shown
        active: root.committed && (root.warmed || root.shown)

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: pickerWindow

            screen: root.screen
            visible: root.committed && root.shown
            color: "transparent"
            exclusiveZone: 0

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "muda-proto-snap-windows"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Normal
            WlrLayershell.keyboardFocus: pickerWindow.visible && !root.dragging ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            mask: root.dragging ? nowhere : null

            Region {
                id: nowhere
            }

            Item {
                id: overlayRoot

                anchors.fill: parent
                visible: root.shown

                readonly property var hoverBox: pickerCard.hoveredZone !== ""
                    ? root.previewBoxForZone(pickerCard.hoveredZone, overlayRoot.width, overlayRoot.height)
                    : null

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closePicker()
                }

                SnapPreview {
                    anchors.fill: parent
                    active: overlayRoot.hoverBox !== null
                    targetX: overlayRoot.hoverBox ? overlayRoot.hoverBox.x : 0
                    targetY: overlayRoot.hoverBox ? overlayRoot.hoverBox.y : 0
                    targetW: overlayRoot.hoverBox ? overlayRoot.hoverBox.w : 0
                    targetH: overlayRoot.hoverBox ? overlayRoot.hoverBox.h : 0
                }

                Connections {
                    target: root

                    function onDragAtChanged(): void {
                        if (root.dragging)
                            pickerCard.dragTo(root.dragAt.x - pickerCard.x, root.dragAt.y - pickerCard.y);
                    }

                    function onDraggingChanged(): void {
                        pickerCard.dragEnd();
                    }
                }

                SnapLayoutPicker {
                    id: pickerCard

                    Component.onCompleted: root.dragCard = pickerCard

                    anchors {
                        top: parent.top
                        topMargin: 20
                        horizontalCenter: parent.horizontalCenter
                    }
                    services: root.services
                    dragged: root.dragging
                    portrait: overlayRoot.height > overlayRoot.width
                    activeWindowTitle: root.activeWindowTitle
                    onZoneSelected: zone => root.applyZone(zone)
                    onCloseRequested: root.closePicker()
                }
            }
        }
    }
}
