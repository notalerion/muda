// SPDX-License-Identifier: GPL-3.0-or-later
// The widgets on the desktop: all of a screen in one window under every other window, which takes the pointer only where a widget
// is. Each window costs threads, a GL context and some 15 to 30 MB, whatever its size: one for each widget was half of the shell
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Variants {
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

    model: root.engine.ready && !root.engine.locked && !root.engine.arranging ? [...new Set(Object.values(root.homes))] : []

    delegate: PanelWindow {
        id: win

        required property string modelData
        readonly property string screenName: win.modelData.split(" ").slice(2).join(" ")
        readonly property var own: Quickshell.screens.find(s => s.name === win.screenName) ?? Quickshell.screens[0]

        // Only a text field needs the keyboard, from the press on it until something else has it. Else a window that opens gets
        // none from Hyprland, as this one could have it
        property bool asking: false
        readonly property bool writing: cards.Window.active && root.isText(cards.Window.activeFocusItem)

        onWritingChanged: win.asking = false

        Timer {
            running: win.asking
            interval: 500
            onTriggered: win.asking = false
        }

        // After a note the keyboard stays in it, also when the wallpaper is clicked: a program that opens takes it
        Connections {
            target: cards.Window.active ? Hyprland : null

            function onRawEvent(event: HyprlandEvent): void {
                const [address, workspace] = event.name === "openwindow" ? event.data.split(",") : [];
                if (!address || workspace !== Hyprland.focusedWorkspace?.name)
                    return;
                if (cards.Window.activeFocusItem)
                    cards.Window.activeFocusItem.focus = false;
                // With a desktop below (windows, nothing) that one says who is next
                if (root.engine.services?.wm?.active === false) {
                    next.address = address;
                    next.restart();
                }
            }
        }

        // Hyprland takes the window for focused already and moves no keyboard, unless this layer has let go before
        Timer {
            id: next

            property string address: ""

            interval: 60
            onTriggered: root.engine.services.wm.focusWindow(next.address)
        }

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
        WlrLayershell.keyboardFocus: win.writing ? WlrKeyboardFocus.OnDemand : win.asking ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
                    values: root.engine.desktopKeys.filter(k => root.homes[k] === win.modelData)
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
                    z: place.held ? 1e9 : place.spot.order ?? 0
                    width: card.shownWidth
                    height: card.shownHeight
                    clip: !place.held

                    Card {
                        id: card

                        engine: root.engine
                        key: place.modelData
                        screen: win.own?.name ?? ""
                        onDesktop: true
                        live: !place.hidden && (!root.engine.still || root.engine.item(place.modelData)?.id === "clock") // a clock that stands would lie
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

        // Sees each press before the widgets do and leaves it to them
        Item {
            anchors.fill: parent

            PointHandler {
                onActiveChanged: {
                    if (active && !win.writing)
                        win.asking = root.textAt(cards, point.position.x, point.position.y);
                }
            }
        }
    }
}
