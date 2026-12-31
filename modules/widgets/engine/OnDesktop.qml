// SPDX-License-Identifier: GPL-3.0-or-later
// The widgets on the desktop: all of a screen in the window of its wallpaper. Those of glass, and what lies on them, have one of
// their own under every other window, which takes the pointer only where a widget is. Each window costs threads, a GL context and
// some 15 to 30 MB, whatever its size: one for each widget was half of the shell
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property var engine

    // Its screen is not there: on the first one, but it comes back
    function screenOf(key: string): var {
        const name = root.engine.item(key)?.desktop?.screen ?? "";
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
    }

    // The window of each widget: "glass 0.1 DP-1". Those of glass have one of their own, which is blurred and lies above the plain one.
    // Only where a widget lies on one of the other kind, in the order of the engine, a further window is above. The numbers are all
    // levels up to its own: when a lower one comes in, those above are made again, as the window made last is on top
    readonly property var homes: {
        const seen = [];
        for (const key of root.engine.desktopKeys) {
            const i = root.engine.item(key), screen = root.screenOf(key);
            const size = root.engine.measure(i.id, i.size), zoom = i.desktop.zoom ?? 1;
            const w = size.width * zoom, h = size.height * zoom;
            const at = root.engine.spot(i.desktop, w, h, Qt.size(screen?.width ?? 1920, screen?.height ?? 1080));
            const glass = i.desktop.dress === "glass";
            let level = glass ? 1 : 0;
            for (const o of seen)
                if (o.screen === screen && at.x < o.x + o.w && o.x < at.x + w && at.y < o.y + o.h && o.y < at.y + h)
                    level = Math.max(level, o.glass === glass ? o.level : o.level + 1);
            seen.push({ key, screen, glass, level, x: at.x, y: at.y, w, h });
        }
        const out = {};
        for (const o of seen.sort((a, b) => a.level - b.level)) {
            const below = seen.filter(s => s.screen === o.screen && s.level <= o.level).map(s => s.level);
            out[o.key] = `${o.glass ? "glass" : "plain"} ${[...new Set(below)].join(".")} ${o.screen?.name ?? ""}`;
        }
        return out;
    }

    function isText(item: var): bool {
        return item instanceof TextInput || item instanceof TextEdit;
    }

    function textAt(item: Item, x: real, y: real): bool {
        for (const c of item.children) {
            if (!c.visible)
                continue;
            const p = c.mapFromItem(item, x, y);
            if (c.contains(p) && (root.isText(c) && !c.readOnly || root.textAt(c, p.x, p.y)))
                return true;
        }
        return false;
    }

    readonly property var shown: root.engine.ready && !root.engine.locked && !root.engine.arranging ? [...new Set(Object.values(root.homes))] : []

    function screenNameOf(home: string): string {
        return home.split(" ").slice(2).join(" ");
    }

    function roomOf(home: string): Item {
        return home.startsWith("plain 0 ") ? root.engine.services?.wallpaper?.roomsByScreen?.[root.screenNameOf(home)]?.above ?? null : null;
    }

    component Cards: Item {
        id: cards

        required property var board
        required property string home
        readonly property var own: Quickshell.screens.find(s => s.name === cards.board.screenNameOf(cards.home)) ?? Quickshell.screens[0]
        property bool asking: false
        readonly property bool writing: cards.Window.active && cards.board.isText(cards.Window.activeFocusItem)
        readonly property int keyboard: cards.writing ? WlrKeyboardFocus.OnDemand : cards.asking ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onWritingChanged: cards.asking = false

        Timer {
            running: cards.asking
            interval: 500
            onTriggered: cards.asking = false
        }

        Repeater {
            model: ScriptModel {
                values: cards.board.engine.desktopKeys.filter(k => cards.board.homes[k] === cards.home)
            }

            delegate: Item {
                id: place

                required property string modelData
                readonly property bool isPlace: true
                readonly property var spot: cards.board.engine.item(place.modelData)?.desktop ?? ({ screen: "", x: 0, y: 0 })
                readonly property point rest: cards.board.engine.spot(place.spot, card.shownWidth, card.shownHeight, Qt.size(cards.own?.width ?? 1920, cards.own?.height ?? 1080))
                property point to
                property point from
                property bool held: false
                // A window that hides all of it, or a full-screen one on its screen: then it rests
                property bool hidden: false
                readonly property bool belowAWindow: {
                    const wm = cards.board.engine.services?.wm;
                    const monName = cards.own?.name ?? "";
                    const at = wm?.activeWorkspaceFor?.(monName);
                    const sx = cards.own?.x ?? 0, sy = cards.own?.y ?? 0;
                    return (wm?.toplevels ?? []).some(t => !t.isMinimized
                        && (t.workspaceId === at || (t.pinned && t.monitor === monName))
                        && ((t.wayland?.fullscreen && (t.monitor === "" || t.monitor === monName))
                            || (t.x <= sx + place.x && t.y <= sy + place.y
                                && t.x + t.width >= sx + place.x + place.width && t.y + t.height >= sy + place.y + place.height)));
                }

                Binding {
                    target: place
                    property: "hidden"
                    value: place.belowAWindow
                    when: !cards.board.engine.services?.wm?.windowLeaving
                    restoreMode: Binding.RestoreNone
                }

                x: place.held ? place.to.x : place.rest.x
                y: place.held ? place.to.y : place.rest.y
                z: place.held ? 1e9 : place.spot.order ?? 0
                width: card.shownWidth
                height: card.shownHeight
                clip: !place.held

                Card {
                    id: card

                    engine: cards.board.engine
                    key: place.modelData
                    screen: cards.own?.name ?? ""
                    onDesktop: true
                    live: !place.hidden && !cards.board.engine.services?.session?.locked && (!cards.board.engine.still || cards.board.engine.glance || cards.board.engine.item(place.modelData)?.id === "clock") // a clock that stands would lie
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
                            cards.board.engine.place(place.modelData, place.to.x, place.to.y);
                            place.held = false;
                        }

                        function onCanceled(): void {
                            place.held = false;
                        }
                    }
                }
            }
        }

        // Sees each press before the widgets do and leaves it to them
        Item {
            anchors.fill: parent

            PointHandler {
                onActiveChanged: {
                    if (active && !cards.writing)
                        cards.asking = cards.board.textAt(cards, point.position.x, point.position.y);
                }
            }
        }
    }

    Variants {
        model: root.shown.filter(h => root.roomOf(h))

        delegate: Cards {
            required property string modelData

            board: root
            home: modelData
            parent: root.roomOf(home)
            anchors.fill: parent
        }
    }

    Variants {
        model: root.shown.filter(h => !root.roomOf(h))

        delegate: PanelWindow {
            id: win

            required property string modelData

            screen: cards.own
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
            WlrLayershell.keyboardFocus: cards.keyboard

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

            Cards {
                id: cards

                board: root
                home: win.modelData
                anchors.fill: parent
            }
        }
    }
}
