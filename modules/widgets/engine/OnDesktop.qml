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
        property point to
        // A window that hides all of it, or a full-screen one on its screen: then it rests
        readonly property bool hidden: {
            const wm = root.engine.services?.wm;
            const monName = win.own?.name ?? "";
            const at = wm?.activeWorkspaceFor?.(monName);
            const sx = win.own?.x ?? 0, sy = win.own?.y ?? 0;
            return (wm?.toplevels ?? []).some(t => !t.isMinimized
                && (t.workspaceId === at || (t.pinned && t.monitor === monName))
                && ((t.wayland?.fullscreen && (t.monitor === "" || t.monitor === monName))
                    || (t.x <= sx + win.x && t.y <= sy + win.y
                        && t.x + t.width >= sx + win.x + win.width && t.y + t.height >= sy + win.y + win.height)));
        }

        function settle(): void {
            const at = root.engine.spot(win.spot, card.shownWidth, card.shownHeight, Qt.size(win.own?.width ?? 1920, win.own?.height ?? 1080));
            win.x = at.x;
            win.y = at.y;
        }

        onSpotChanged: win.settle()
        onOwnChanged: win.settle()
        onImplicitWidthChanged: win.settle()
        onImplicitHeightChanged: win.settle()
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

        // The copy goes when the window has arrived
        Timer {
            id: landing

            interval: 150
        }

        LazyLoader {
            id: copy

            active: card.held || landing.running

            PanelWindow {
                screen: win.own
                color: "transparent"
                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }
                exclusionMode: ExclusionMode.Ignore
                mask: Region {}
                WlrLayershell.namespace: "muda-widget-copy"
                WlrLayershell.layer: WlrLayer.Bottom

                Card {
                    x: win.to.x
                    y: win.to.y
                    engine: root.engine
                    key: win.modelData
                    screen: win.own?.name ?? ""
                    onDesktop: true
                    live: true
                    dress: card.dress
                    wears: card.wears
                    zoom: card.zoom
                }
            }
        }

        Card {
            id: card

            opacity: copy.item?.backingWindowVisible ? 0 : 1

            property point from
            property bool held: false

            engine: root.engine
            key: win.modelData
            screen: win.own?.name ?? ""
            onDesktop: true
            live: !win.hidden
            dress: win.spot.dress ?? "card"
            wears: win.spot.effect
            zoom: win.spot.zoom ?? 1

            Connections {
                target: card.grip

                function onPressed(event: var): void {
                    card.from = Qt.point(event.x, event.y);
                }

                // The window stays where it was taken until it is let go: moved while held, it would measure the pointer
                // against a place it has already left, and jump. What moves is a copy, on a window that keeps still
                function onPositionChanged(event: var): void {
                    if (!card.grip.pressed || !(event.buttons & Qt.LeftButton))
                        return;
                    const dx = (event.x - card.from.x) * card.scale, dy = (event.y - card.from.y) * card.scale;
                    if (!card.held && Math.hypot(dx, dy) < 8)
                        return;
                    card.held = true;
                    win.to = Qt.point(Math.max(0, Math.min(win.x + dx, win.own.width - card.shownWidth)), Math.max(0, Math.min(win.y + dy, win.own.height - card.shownHeight)));
                }

                function onReleased(): void {
                    if (!card.held)
                        return;
                    card.held = false;
                    landing.restart();
                    root.engine.place(win.modelData, win.to.x, win.to.y);
                }
            }
        }
    }
}
