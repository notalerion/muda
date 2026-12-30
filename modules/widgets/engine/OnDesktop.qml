// SPDX-License-Identifier: GPL-3.0-or-later
// The widgets on the desktop: all of a screen in one window under every other window, which takes the pointer only where a widget
// is. Each window costs threads, a GL context and some 15 to 30 MB, whatever its size: one for each widget was half of the shell
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    id: root

    required property var engine

    // Its screen is not there: on the first one, but it comes back
    function screenOf(key: string): var {
        const name = root.engine.item(key)?.desktop?.screen ?? "";
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
    }

    // Those of glass have a window of their own, which is blurred
    function windowOf(key: string): string {
        return `${root.engine.item(key)?.desktop?.dress === "glass" ? "glass" : "plain"} ${root.screenOf(key)?.name ?? ""}`;
    }

    model: root.engine.ready && !root.engine.locked && !root.engine.arranging ? [...new Set(root.engine.desktopKeys.map(k => root.windowOf(k)))] : []

    delegate: PanelWindow {
        id: win

        required property string modelData
        readonly property string screenName: win.modelData.slice(6)
        readonly property var own: Quickshell.screens.find(s => s.name === win.screenName) ?? Quickshell.screens[0]

        screen: win.own
        color: "transparent"
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }
        exclusionMode: ExclusionMode.Ignore
        mask: Region {
            regions: places.instances
        }
        // Blurred: hypr/hyprland/rules.lua
        WlrLayershell.namespace: win.modelData.startsWith("glass") ? "muda-widget-glass" : "muda-widget"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Variants {
            id: places

            model: [...cards.children].filter(c => c.isPlace)

            delegate: Region {
                required property var modelData

                x: modelData.x
                y: modelData.y
                width: modelData.width
                height: modelData.height
            }
        }

        Item {
            id: cards

            anchors.fill: parent

            Repeater {
                model: ScriptModel {
                    values: root.engine.desktopKeys.filter(k => root.windowOf(k) === win.modelData)
                }

                delegate: Item {
                    id: place

                    required property string modelData
                    readonly property bool isPlace: true
                    readonly property var spot: root.engine.item(place.modelData)?.desktop ?? ({ screen: "", x: 0, y: 0 })
                    readonly property point rest: root.engine.spot(place.spot, card.shownWidth, card.shownHeight, Qt.size(win.own?.width ?? 1920, win.own?.height ?? 1080))
                    property point to
                    property point from
                    property bool held: false
                    // A window that hides all of it, or a full-screen one on its screen: then it rests
                    readonly property bool hidden: {
                        const wm = root.engine.services?.wm;
                        const monName = win.own?.name ?? "";
                        const at = wm?.activeWorkspaceFor?.(monName);
                        const sx = win.own?.x ?? 0, sy = win.own?.y ?? 0;
                        return (wm?.toplevels ?? []).some(t => !t.isMinimized
                            && (t.workspaceId === at || (t.pinned && t.monitor === monName))
                            && ((t.wayland?.fullscreen && (t.monitor === "" || t.monitor === monName))
                                || (t.x <= sx + place.x && t.y <= sy + place.y
                                    && t.x + t.width >= sx + place.x + place.width && t.y + t.height >= sy + place.y + place.height)));
                    }

                    x: place.held ? place.to.x : place.rest.x
                    y: place.held ? place.to.y : place.rest.y
                    z: place.held ? 1 : 0
                    width: card.shownWidth
                    height: card.shownHeight
                    clip: !place.held

                    Card {
                        id: card

                        engine: root.engine
                        key: place.modelData
                        screen: win.own?.name ?? ""
                        onDesktop: true
                        live: !place.hidden
                        dress: place.spot.dress ?? "card"
                        wears: place.spot.effect
                        zoom: place.spot.zoom ?? 1

                        Connections {
                            target: card.grip

                            function onPressed(event: var): void {
                                place.from = card.grip.mapToItem(place, event.x, event.y);
                                card.grip.forceActiveFocus(); // a text field elsewhere lets go of the keyboard
                            }

                            // Measured against the window, which keeps still
                            function onPositionChanged(event: var): void {
                                if (!card.grip.pressed || !(event.buttons & Qt.LeftButton))
                                    return;
                                const p = card.grip.mapToItem(cards, event.x, event.y);
                                const x = p.x - place.from.x, y = p.y - place.from.y;
                                if (!place.held && Math.hypot(x - place.x, y - place.y) < 8)
                                    return;
                                place.to = Qt.point(Math.max(0, Math.min(x, cards.width - place.width)), Math.max(0, Math.min(y, cards.height - place.height)));
                                place.held = true;
                            }

                            function onReleased(): void {
                                if (!place.held)
                                    return;
                                root.engine.place(place.modelData, place.to.x, place.to.y);
                                place.held = false;
                            }

                            function onCanceled(): void {
                                place.held = false;
                            }
                        }
                    }
                }
            }
        }
    }
}
