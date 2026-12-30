// SPDX-License-Identifier: GPL-3.0-or-later
// The panels behind keys (emoji, layouts, shortcuts, magnifier). A style brings its own as slots; without
// one the simple panel of the nothing style comes with Caelestia's font and colours, only while it is open.
// Also the requests of these keys that are not a panel.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia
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

    readonly property var slots: ["emoji", "layouts", "shortcuts", "magnifier"]
    property var panel: null
    property string panelSlot: ""

    function show(slot: string, how: string): void {
        const name = Hypr.focusedMonitor?.name ?? "";
        const bus = root.provides(slot) ? root.bus : ownBus;
        if (how === "close") {
            for (const s of Quickshell.screens)
                bus.close(slot, s.name);
            return;
        }
        if (bus === ownBus && !root.build(slot, name))
            return;
        if (how === "open")
            bus.open(slot, name);
        else
            bus.toggle(slot, name);
    }

    function build(slot: string, name: string): bool {
        const screen = Quickshell.screens.find(s => s.name === name);
        if (root.panel && root.panelSlot === slot && root.panel.screen === screen)
            return true;
        if (!screen)
            return false;
        root.drop();
        const dir = Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles");
        const part = Qt.createComponent(`file://${dir}/slots/${slot}/nothing/Surface.qml`);
        const c = Colours.palette;
        const mode = Colours.light ? "light" : "dark";
        root.panel = part.createObject(root, {
            screen: screen,
            committed: true,
            bus: ownBus,
            services: {
                emoji: root.services.emoji,
                layouts: root.services.layouts,
                shortcuts: root.services.shortcuts,
                magnifier: root.services.magnifier,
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
        Qt.callLater(() => CUtils.trimHeap());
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
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "custom")
                return;
            const parts = String(event.data ?? "").trim().split(">>");
            if (parts[0] !== "muda-shell")
                return;
            if (parts[1] === "toggle" && root.slots.includes(parts[2]) && !root.provides(parts[2])) {
                root.show(parts[2], "toggle"); // those of a style are opened by ProfileHost
            } else if (parts[1] === "toggle" && parts[2] === "wallpaper" && !root.provides("wallpaper")) {
                // Caelestia itself chooses wallpapers in its launcher
                const screenState = ShellState.forActive();
                if (screenState) {
                    LauncherServices.Actions.startWith = screenState.launcher ? "" : `${GlobalConfig.launcher.actionPrefix}wallpaper `;
                    screenState.launcher = !screenState.launcher;
                }
            } else if (parts[1] === "event" && (parts[2] === "layouts.next" || parts[2] === "layouts.prev")) {
                root.services.layouts.step(parts[2] === "layouts.next" ? 1 : -1);
                root.show("layouts", "open");
            } else if (parts[1] === "files") {
                root.services.session.execApp("explorer");
            } else if (parts[1] === "settings") {
                root.services.session.openSettings(parts[2]);
            } else if (parts[1] === "magnifier") {
                const zoom = Number(parts[2]);
                if (!(zoom >= 1))
                    return;
                root.services.magnifier.pointer = Qt.point(Number(parts[3] ?? 0.5), Number(parts[4] ?? 0.5));
                root.services.magnifier.zoom = zoom;
                root.services.system.magnifier = zoom > 1;
                root.show("magnifier", zoom > 1 ? "open" : "close");
            }
        }
    }
}
