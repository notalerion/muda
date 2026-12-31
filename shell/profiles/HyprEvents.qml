// SPDX-License-Identifier: GPL-3.0-or-later
// What the Lua of Hyprland tells the shell (hl.dsp.event), told on to the parts: "muda-snap>>TOPIC>>a,b,c" of
// hypr/hyprland/snap.lua, "muda-shell>>toggle>>SLOT" and "muda-shell>>event>>TOPIC" of keys and tools
// From: ProfileHost.qml
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Scope {
    id: root

    required property bool enabled
    required property SlotBus bus
    required property var provides

    function snap(topic: string, text: string): void {
        const [screen, ...rest] = text.split(",");
        const area = ([x, y, w, h]) => ({ x: Number(x), y: Number(y), w: Number(w), h: Number(h) });
        if (topic === "preview") {
            const [zone, ...at] = rest;
            root.bus.emit("snap.preview", zone ? screen : "", zone ? Object.assign({ zone: zone }, area(at)) : { clear: true });
        } else if (topic === "assist") {
            const windows = rest.slice(4);
            root.bus.emit("snap.assist", windows.length ? screen : "", Object.assign({ windows: windows }, area(rest)));
        } else if (topic === "layouts" || topic === "rest") {
            const [x, y, address] = rest;
            root.bus.emit(`snap.${topic}`, address ? screen : "", address ? { x: Number(x), y: Number(y), address: address } : { drop: screen === "drop", now: screen === "clear" });
        }
    }

    Connections {
        target: Hyprland
        enabled: root.enabled

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "custom")
                return;
            const [, from, topic, said] = /^muda-(snap|shell)>>(\w+)>>([^]*)$/.exec(String(event.data ?? "")) ?? [];
            const text = String(said ?? "").trim();
            if (from === "snap")
                root.snap(topic, text);
            else if (topic === "toggle" && root.provides(text))
                root.bus.toggle(text, Hypr.focusedMonitor?.name ?? "");
            else if (topic === "event" && text !== "")
                root.bus.emit(text, "", ["altTab.next", "altTab.prev"].includes(text) ? { holdAlt: true } : null);
        }
    }
}
