// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/wall/Walls.qml, its window (GPL-3.0)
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

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-wallpaper-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool visible: root.alive

    function close(): void {
        root.bus.close("wallpaper", root.screenName);
    }

    onCommittedChanged: {
        if (!root.committed)
            root.open = root.alive = false;
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "wallpaper" || (screenName !== "" && screenName !== root.screenName))
                return;
            root.open = isOpen;
            if (isOpen)
                root.alive = true;
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.close();
        }
    }

    LazyLoader {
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
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Walls {
                screen: root.screen
                services: root.services
                t: win.shown
                onClosed: root.close()
            }
        }
    }
}
