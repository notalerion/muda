// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 snap preview overlay and snap layout picker slot.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.pieces
import "../../../styles/windows"
import "Zones.js" as Zones

WPanel {
    id: root

    property string draggedWindow: ""
    property point dragAt
    readonly property bool dragging: root.draggedWindow !== ""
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
        if (!root.open)
            return "";
        const list = root.services?.wm?.toplevels ?? [];
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (w && w.activated && (w.monitor === "" || w.monitor === root.screenName))
                return String(root.services.apps?.formatTitle?.(w.appId, w.title) || w.title || w.appId || "");
        }
        return "";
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
        root.services.wm.snapWindow("", zone);
        root.dismiss();
    }

    slot: "snap"
    view: PanelView {
        id: view

        firstFocus: choice
        motion: way

        AtOnce {
            id: way
        }

        Choice {
            id: choice

            focus: true
        }
    }
    onOpenChanged: {
        const options = root.services?.multitasking;
        if (root.open && options && !(options.get("snap") && options.get("snapLayouts")))
            root.dismiss();
    }
    onCommittedChanged: {
        if (!root.committed) {
            root.previewActive = false;
            root.assist = null;
            root.rest = null;
            root.draggedWindow = "";
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.previewActive = false;
                root.assist = null;
                root.rest = null;
            }
        }
    }

    Connections {
        target: root.bus

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic.startsWith("window.menu ")) {
                if (!root.committed || !root.screen)
                    return;
                const req = topic.slice("window.menu ".length);
                const parts = req.split(",");
                const lx = Number(parts[1]) - root.screen.x;
                const ly = Number(parts[2]) - root.screen.y;
                if (parts.length === 5 && lx >= 0 && ly >= 0 && lx < root.screen.width && ly < root.screen.height) {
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

    Loader {
        active: root.committed && root.dragging

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            screen: root.screen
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
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            mask: Region {}

            Choice {
                id: dragChoice

                dragged: true
                Component.onCompleted: {
                    root.dragCard = dragChoice.card;
                    dragChoice.follow();
                }
                Component.onDestruction: root.dragCard = null

                Connections {
                    target: root

                    function onDragAtChanged(): void {
                        dragChoice.follow();
                    }
                }
            }
        }
    }

    component Choice: FocusScope {
        id: choice

        property bool dragged: false
        readonly property alias card: pickerCard
        readonly property bool chosen: pickerCard.hoveredZone !== ""
        readonly property rect box: choice.chosen ? Zones.rect(pickerCard.hoveredZone, choice.width, choice.height, 6, 6) : Qt.rect(0, 0, 0, 0)

        function follow(): void {
            pickerCard.dragTo(root.dragAt.x - pickerCard.x, root.dragAt.y - pickerCard.y);
        }

        anchors.fill: parent

        SnapPreview {
            anchors.fill: parent
            active: choice.chosen
            targetX: choice.box.x
            targetY: choice.box.y
            targetW: choice.box.width
            targetH: choice.box.height
        }

        SnapLayoutPicker {
            id: pickerCard

            anchors {
                top: parent.top
                topMargin: 20
                horizontalCenter: parent.horizontalCenter
            }
            services: root.services
            dragged: choice.dragged
            portrait: choice.height > choice.width
            activeWindowTitle: root.activeWindowTitle
            onZoneSelected: zone => root.applyZone(zone)
            onCloseRequested: root.dismiss()
        }
    }
}
