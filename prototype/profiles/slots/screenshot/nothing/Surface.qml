// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its windows (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool alive: false
    property string openedOn: ""
    property var action: null
    property int delay: 0

    property string shot: ""
    property rect shotArea
    property bool editing: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-screenshot-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool locked: root.services?.session?.locked === true
    readonly property bool visible: root.alive
    readonly property bool mapped: Boolean((aim.item as PanelWindow)?.backingWindowVisible)
    readonly property bool showsCards: root.committed && !root.locked

    function close(): void {
        root.bus.close("screenshot", root.openedOn);
        root.bus.close("screenshot", root.screenName);
    }

    function closeAndRun(seconds: int, action: var): void {
        root.action = action;
        root.delay = seconds;
        root.alive = false;
        root.close();
        if (!root.mapped)
            gone.restart();
    }

    function forget(): void {
        root.action = null;
        root.alive = root.editing = false;
        root.shot = "";
        gone.stop();
    }

    function hold(on: bool): void {
        root.services.capture.cardHolders += on ? 1 : -1;
    }

    onMappedChanged: {
        if (!root.mapped && root.action)
            gone.restart();
    }
    onShowsCardsChanged: {
        root.hold(root.showsCards);
        if (root.showsCards)
            return;
        root.forget();
        if (root.open)
            root.close();
    }
    Component.onDestruction: {
        if (root.showsCards)
            root.hold(false);
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Timer {
        id: gone

        interval: 50 + root.delay * 1000
        onTriggered: {
            const action = root.action;
            root.action = null;
            action?.();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "screenshot")
                return;
            root.open = isOpen && root.showsCards;
            root.openedOn = isOpen ? screenName : "";
            if (root.open) {
                root.forget();
                root.alive = true;
            }
        }
    }

    Connections {
        target: root.services?.capture ?? null

        function onTaken(file: string, area: rect, edit: bool): void {
            const x = area.x + area.width / 2 - root.screen.x;
            const y = area.y + area.height / 2 - root.screen.y;
            if (!root.showsCards || x < 0 || y < 0 || x >= root.screen.width || y >= root.screen.height)
                return;
            root.shot = "";
            root.shotArea = Qt.rect(area.x - root.screen.x, area.y - root.screen.y, area.width, area.height);
            root.editing = edit;
            root.shot = file;
        }
    }

    LazyLoader {
        id: aim

        active: root.committed && root.alive

        component: PanelWindow {
            id: win

            property real shown: 0

            Component.onCompleted: win.shown = Qt.binding(() => root.open ? 1 : 0)
            onShownChanged: {
                if (win.shown === 0 && !root.open)
                    root.alive = false;
            }

            Behavior on shown {
                NumberAnimation {
                    duration: Theme.t
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.glide
                }
            }

            screen: root.screen
            anchors { left: true; right: true; top: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.keyboardFocus: root.open && root.openedOn === root.screenName ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Aim {
                screen: root.screen
                services: root.services
                t: win.shown
                onCancelled: root.close()
                onFired: (seconds, action) => root.closeAndRun(seconds, action)
            }
        }
    }

    LazyLoader {
        active: root.shot !== "" && !root.editing

        component: Fired {
            screen: root.screen
            services: root.services
            shot: root.shot
            area: root.shotArea
            surfaceNamespace: root.surfaceNamespace
            onEdit: root.editing = true
            onDone: root.shot = ""
        }
    }

    LazyLoader {
        active: root.shot !== "" && root.editing

        component: Editor {
            screen: root.screen
            services: root.services
            shot: root.shot
            ratioWidth: root.shotArea.width
            surfaceNamespace: root.surfaceNamespace
            onDone: {
                root.shot = "";
                root.editing = false;
            }
        }
    }
}
