// SPDX-License-Identifier: GPL-3.0-or-later
// The widgets on the desktop: each in a window as large as itself, under every other window, so that nothing beside it takes a click
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    id: root

    required property var engine

    model: root.engine.ready && !root.engine.locked && !root.engine.arranging ? root.engine.desktopKeys : []

    delegate: PanelWindow {
        id: win

        required property string modelData
        readonly property var spot: root.engine.item(win.modelData)?.desktop ?? ({ screen: "", x: 0, y: 0 })
        // Its screen is not there: on the first one, but it comes back
        readonly property var own: Quickshell.screens.find(s => s.name === win.spot.screen) ?? Quickshell.screens[0]
        property real x: 0
        property real y: 0
        // A window that hides all of it: then it rests
        readonly property bool hidden: {
            const wm = root.engine.services?.wm;
            const at = wm?.activeWorkspaceFor?.(win.own?.name ?? "");
            const sx = win.own?.x ?? 0, sy = win.own?.y ?? 0;
            return (wm?.toplevels ?? []).some(t => t.workspaceId === at && !t.isMinimized && t.x <= sx + win.x && t.y <= sy + win.y
                && t.x + t.width >= sx + win.x + win.width && t.y + t.height >= sy + win.y + win.height);
        }

        function settle(): void {
            win.x = Math.max(0, Math.min(win.spot.x, (win.own?.width ?? 1920) - card.shownWidth));
            win.y = Math.max(0, Math.min(win.spot.y, (win.own?.height ?? 1080) - card.shownHeight));
        }

        onSpotChanged: win.settle()
        onOwnChanged: win.settle()
        Component.onCompleted: win.settle()

        screen: win.own
        color: "transparent"
        implicitWidth: card.shownWidth
        implicitHeight: card.shownHeight
        anchors {
            left: true
            top: true
        }
        margins {
            left: win.x
            top: win.y
        }
        exclusionMode: ExclusionMode.Ignore
        // The one that is glass is blurred (hypr/hyprland/rules.lua); a new window each time it is dressed
        WlrLayershell.namespace: root.engine.item(win.modelData)?.desktop?.dress === "glass" ? "muda-widget-glass" : "muda-widget"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Card {
            id: card

            property point from
            property bool held: false

            engine: root.engine
            key: win.modelData
            screen: win.own?.name ?? ""
            onDesktop: true
            live: !win.hidden
            dress: win.spot.dress ?? "card"
            zoom: win.spot.zoom ?? 1

            Connections {
                target: card.grip

                function onPressed(event: var): void {
                    card.from = Qt.point(event.x, event.y);
                }

                // The window goes with the pointer, so each step is measured from the place where it was taken
                function onPositionChanged(event: var): void {
                    if (!card.grip.pressed || !(event.buttons & Qt.LeftButton))
                        return;
                    const dx = (event.x - card.from.x) * card.zoom, dy = (event.y - card.from.y) * card.zoom;
                    if (!card.held && Math.hypot(dx, dy) < 8)
                        return;
                    card.held = true;
                    win.x = Math.max(0, Math.min(win.x + dx, win.own.width - card.shownWidth));
                    win.y = Math.max(0, Math.min(win.y + dy, win.own.height - card.shownHeight));
                }

                function onReleased(): void {
                    if (card.held)
                        root.engine.place(win.modelData, win.x, win.y);
                    card.held = false;
                }
            }
        }
    }
}
