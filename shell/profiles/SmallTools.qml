// SPDX-License-Identifier: GPL-3.0-or-later
// The panels behind keys (clipboard, emoji, layouts, shortcuts, magnifier, project). A style brings its own as slots; without
// one the simple panel of the nothing style comes with Caelestia's font and colours, only while it is open.
// Also the requests of these keys that are not a panel.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.launcher.services as LauncherServices
import qs.services

Scope {
    id: root

    required property var services
    required property var bus
    // Whether the style in use has this slot
    required property var provides

    readonly property var slots: ["emoji", "layouts", "shortcuts", "magnifier", "project"]
    property var panel: null
    property string panelSlot: ""

    function show(slot: string, how: string, on = ""): void {
        const focused = on || (Hypr.focusedMonitor?.name ?? "");
        const name = Quickshell.screens.some(s => s.name === focused) ? focused : Quickshell.screens[0]?.name ?? "";
        const bus = root.provides(slot) ? root.bus : ownBus;
        if (how === "close") {
            for (const screen of new Set([...Quickshell.screens.map(s => s.name), ...Object.keys(bus.openByScreen)]))
                bus.close(slot, screen);
            return;
        }
        if (bus === ownBus && !root.build(slot, name))
            return;
        if (how === "open")
            bus.open(slot, name);
        else
            bus.toggle(slot, name);
    }

    function shows(slot: string): bool {
        const bus = root.provides(slot) ? root.bus : ownBus;
        return Quickshell.screens.some(s => bus.isOpen(slot, s.name));
    }

    function project(): void {
        const displays = root.services.displays;
        if (displays.trying)
            return;
        if (root.shows("project")) {
            displays.step(1);
            return;
        }
        displays.beginChoice();
        root.show("project", "open");
    }

    Timer {
        interval: 400
        repeat: true
        running: root.services.displays.trying
        onTriggered: {
            if (!root.shows("project"))
                root.show("project", "open");
        }
    }

    Connections {
        target: root.services.displays

        function onPanelDone(): void {
            root.show("project", "close");
        }
    }

    Connections {
        target: root.services.clipboard

        function onAsked(screenName: string, place: var): void {
            const past = root.services.clipboard;
            if (!past.available)
                return;
            past.place = root.shows("clipboard") ? null : place;
            root.show("clipboard", "toggle", screenName);
        }
    }

    function build(slot: string, name: string): bool {
        const screen = Quickshell.screens.find(s => s.name === name);
        if (root.panel && root.panelSlot === slot && root.panel.screen === screen)
            return true;
        if (!screen)
            return false;
        root.drop();
        const dir = Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles");
        const part = Qt.createComponent(`file://${dir}/slots/${slot}/nothing/${["emoji", "clipboard"].includes(slot) ? "Plain" : "Surface"}.qml`);
        const c = Colours.palette;
        const mode = Colours.mode === ColoursImpl.Light ? "light" : "dark";
        root.panel = part.createObject(root, {
            screen: screen,
            committed: true,
            bus: ownBus,
            services: {
                clipboard: root.services.clipboard,
                emoji: root.services.emoji,
                layouts: root.services.layouts,
                shortcuts: root.services.shortcuts,
                magnifier: root.services.magnifier,
                displays: root.services.displays,
                wm: root.services.wm,
                i18n: root.services.i18n,
                session: root.services.session,
                profile: { mode: mode }
            },
            tokens: {
                plain: true,
                fontFamily: Tokens.font.body.small.family,
                mode: mode,
                bg: String(c.surface),
                surface: String(c.surfaceContainer),
                raised: String(c.surfaceContainerHigh),
                fg: String(c.onSurface),
                muted: String(c.onSurfaceVariant),
                accent: String(c.primary),
                border: String(c.surfaceContainerHighest)
            }
        });
        if (!root.panel) {
            console.warn(`Panel ${slot}: ${part.errorString()}`);
            part.destroy();
            return false;
        }
        part.destroy();
        root.panelSlot = slot;
        return true;
    }

    function drop(): void {
        const old = root.panel;
        root.panel = null;
        root.panelSlot = "";
        ownBus.openByScreen = ({});
        old?.destroy();
    }

    SlotBus {
        id: ownBus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            if (!isOpen && slot === root.panelSlot)
                Qt.callLater(() => {
                    if (root.panel && !root.panel.open)
                        root.drop();
                });
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "toggle" && !root.provides(text)) { // those of a style are opened by HyprEvents
                if (root.slots.includes(text))
                    root.show(text, "toggle");
                else if (text === "wallpaper")
                    root.askWallpaper();
            } else if (topic === "event" && (text === "layouts.next" || text === "layouts.prev")) {
                root.services.layouts.step(text === "layouts.next" ? 1 : -1);
                root.show("layouts", "open");
            } else if (topic === "event" && text === "project.next") {
                root.project();
            } else if (topic === "files") {
                root.services.session.execApp("explorer");
            } else if (topic === "settings") {
                root.services.session.openSettings(text);
            } else if (topic === "magnifier") {
                root.magnify(...text.split(">>").map(Number));
            }
        }
    }

    // Caelestia itself chooses wallpapers in its launcher
    function askWallpaper(): void {
        const screenState = ShellState.forActive();
        if (!screenState)
            return;
        LauncherServices.Actions.startWith = screenState.launcher ? "" : `${GlobalConfig.launcher.actionPrefix}wallpaper `;
        screenState.launcher = !screenState.launcher;
    }

    function magnify(zoom: real, x = 0.5, y = 0.5): void {
        if (!(zoom >= 1))
            return;
        root.services.magnifier.pointer = Qt.point(x, y);
        root.services.magnifier.zoom = zoom;
        root.services.system.zoom = zoom;
        root.show("magnifier", zoom > 1 ? "open" : "close");
    }
}
