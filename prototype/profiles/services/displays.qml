// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Stub: the choice of the main screen without the settings behind it. Rule: shell/profiles/services/displays.qml
QtObject {
    id: root

    readonly property bool free: false
    readonly property bool asking: false
    readonly property int left: 0
    property string chosen: ""
    property var options: ({})
    readonly property var defaults: ({ popups: "main", hold: true, remember: true })
    readonly property var list: [...Quickshell.screens].map(s => ({
                name: s.name,
                key: s.name,
                model: s.model,
                width: s.width,
                height: s.height,
                rate: 60,
                x: s.x,
                y: s.y,
                scale: 1,
                transform: 0,
                modes: []
            }))
    readonly property string main: {
        const all = root.list;
        const flat = all.filter(s => s.width >= s.height).sort((a, b) => b.width * b.height - a.width * a.height);
        return (all.find(s => s.name === root.chosen) ?? flat[0] ?? all[0])?.name ?? "";
    }
    readonly property var turns: []

    function setMain(name: string): void { root.chosen = name; }
    function get(key: string): var { return root.options[key] ?? root.defaults[key]; }
    function set(key: string, value: var): void { root.options = Object.assign({}, root.options, { [key]: value }); }
    function shows(name: string): bool {
        const where = root.get("popups");
        const focused = where === "focus" ? Hyprland.focusedMonitor?.name ?? "" : "";
        return where === "all" || name === (focused || root.main);
    }
    function identify(): void {}
    function size(s: var): var { return { w: s.width, h: s.height }; }
    function settle(screens: var, first: string): var { return screens; }
    function scales(s: var): var { return []; }
    function resolutions(s: var): var { return []; }
    function rates(s: var): var { return []; }
    function current(s: var, what: string): var { return null; }
    function pick(s: var, what: string, value: var, first: string): void {}
    function change(parts: var, first: string): void {}
    property string mode: "extend"
    readonly property var modes: ["first", "duplicate", "extend", "second"]
    readonly property var outputs: ["one", "two"]
    property int choice: 2
    property bool keepLit: false
    readonly property int modeLeft: 0
    readonly property bool trying: false
    signal modeKept(screens: string, mode: string)
    signal panelDone
    function project(mode: string): bool { root.mode = mode; return true; }
    function tryMode(mode: string): void { root.mode = mode; root.panelDone(); }
    function keepMode(): void {}
    function dropMode(): void {}
    function step(by: int): void { root.choice = (root.choice + by + 4) % 4; }
    function pressed(event: var): bool { return false; }
    function keep(): void {}
    function revert(): void {}
}
