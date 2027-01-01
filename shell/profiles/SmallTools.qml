// SPDX-License-Identifier: GPL-3.0-or-later
// The panels behind keys (clipboard, emoji, layouts, shortcuts, magnifier, project, cast), and the choice of what a program may see (share). A style brings its own as slots; without
// one the simple panel of the nothing style comes with Caelestia's font and colours, only while it is open.
// Also the requests of these keys that are not a panel.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.modules.launcher.services as LauncherServices
import qs.services

Scope {
    id: root

    required property var services
    required property var bus
    // Whether the style in use has this slot
    required property var provides

    readonly property var slots: ["emoji", "layouts", "shortcuts", "magnifier", "project", "cast"]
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
        target: root.services.cast

        function onAsked(): void {
            root.show("cast", "open");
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

    function askShare(): void {
        root.show("share", "open");
        if (!root.shows("share"))
            root.services.share.giveUp();
    }

    Connections {
        target: root.services.share

        function onAsked(): void {
            root.askShare();
        }
        function onEnded(): void {
            root.show("share", "close");
        }
        function onMarkingChanged(): void {
            if (root.services.share.marking)
                root.show("share", "close");
            else if (root.services.share.open)
                root.askShare();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "share" && !isOpen)
                root.services.share.dismissed();
        }
    }

    LazyLoader {
        active: root.services.share.marking

        MarkPart {
            hint: root.services.i18n.tr("Drag over the part to share")
            onMarked: (screenName, area) => root.services.share.marked(screenName, area)
            onCancelled: root.services.share.marking = false
        }
    }

    function build(slot: string, name: string): bool {
        const screen = Quickshell.screens.find(s => s.name === name);
        if (root.panel && root.panelSlot === slot && root.panel.screen === screen)
            return true;
        if (!screen)
            return false;
        root.drop();
        const part = Qt.createComponent(`${PlainLook.parts}/${slot}/nothing/${["emoji", "clipboard"].includes(slot) ? "Plain" : "Surface"}.qml`);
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
                cast: root.services.cast,
                wm: root.services.wm,
                share: root.services.share,
                apps: root.services.apps,
                i18n: root.services.i18n,
                session: root.services.session,
                profile: { mode: PlainLook.tokens.mode }
            },
            tokens: PlainLook.tokens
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
        if (root.panelSlot === "share")
            root.services.share.dismissed();
        root.panel = null;
        root.panelSlot = "";
        ownBus.openByScreen = ({});
        old?.destroy();
    }

    SlotBus {
        id: ownBus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            if (!isOpen && slot === "share")
                root.services.share.dismissed();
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
            } else if (topic === "event" && text === "clipboard.words") {
                root.services.clipboard.pasteWords("");
            } else if (topic === "files") {
                root.services.session.execApp("explorer");
            } else if (topic === "settings") {
                root.services.session.openSettings(text);
            } else if (topic === "magnifier") {
                root.magnify(...text.split(">>").map(Number));
            } else if (topic === "magnifierbegins") {
                root.services.magnifier.begin(...text.split(">>"));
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
