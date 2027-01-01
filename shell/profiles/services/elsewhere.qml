// SPDX-License-Identifier: GPL-3.0-or-later
// Windows on the other screens, one of which may be dark with its cable in: bring them here, and put them back
// From: wm.qml; hypr/hyprland/fetch.lua moves them
import QtQuick
import Quickshell
import qs.services

QtObject {
    id: root

    property bool fetched: false

    readonly property Connections _hyprland: Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "fetched")
                root.fetched = text === "1";
        }
        function onConfigReloaded(): void {
            root.fetched = false;
        }
    }

    // [{ address, title }]
    function windowsBeside(screenName: string): var {
        if (Quickshell.screens.length < 2)
            return [];
        return Object.entries(Hypr.windowFacts).filter(([, w]) => w.ipc?.class && w.ipc.mapped && w.workspace && !String(w.workspace.name).startsWith("special") && !["", "FALLBACK", screenName].includes(w.monitor)).map(([address, w]) => ({ address: address, title: String(w.ipc.title || w.ipc.class) }));
    }

    function offers(screenName: string): bool {
        return Quickshell.screens.length > 1 && (root.fetched || root.windowsBeside(screenName).length > 0);
    }

    function bring(address: string, screenName: string): void {
        Hypr.extras.message(`eval require("hyprland.fetch").one(${Hypr.luaString(Hypr.windowAddress(address))}, ${Hypr.luaString(screenName)})`);
    }

    // All of them, or back where they were
    function press(screenName: string): void {
        Hypr.extras.message(`eval require("hyprland.fetch").${root.fetched ? "back" : "all"}(${Hypr.luaString(screenName)})`);
    }
}
