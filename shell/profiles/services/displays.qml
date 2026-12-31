// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "displays.js" as Screens

// Resolution, rate, scale, orientation and place of the screens. A change is tried at once and goes
// back by itself after 15 seconds, unless keep() is called; kept ones are in STATE/displays.json,
// per monitor description. hypr/hyprland.lua reads that file at login. No file of the user is written.
// Also the main screen, that everything else asks for here; hypr/hyprland/displays.lua has the same rule.
Scope {
    id: root

    // Projecting: "extend", "duplicate", "first" (this screen only) or "second" (the others only).
    // While screens are duplicated or off, nothing else here can be changed
    property string mode: "extend"
    readonly property bool free: root.mode === "extend"
    readonly property var modes: ["first", "duplicate", "extend", "second"]
    // The screens as they were before the first change
    property var arrangement: []
    property string mainBefore: ""
    property string setBefore: ""
    readonly property var outputs: root.arrangement.length > 0 ? root.arrangement.map(m => m.output) : [...Hypr.monitors.values].filter(m => m.name !== "FALLBACK").sort((a, b) => a.id - b.id).map(m => m.name)
    readonly property string first: root.outputs.find(n => Screens.isPanel(n)) ?? root.outputs.find(n => n === (root.arrangement.length > 0 ? root.mainBefore : root.main)) ?? root.outputs[0] ?? ""
    // The panel of Win + P: the place in `modes` that is lit, and in its question whether "Keep" is
    property int choice: 2
    property bool keepLit: false
    // Seconds left to say "Keep"; then modeBefore comes back
    property int modeLeft: 0
    property string modeBefore: "extend"
    readonly property bool trying: root.modeLeft > 0
    readonly property string session: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""
    property bool taken: false

    signal modeKept(screens: string, mode: string)
    signal panelDone
    // { name, size, was, set }: the energy saver holds this screen at `set` for a while; kept is what it was
    property var slowed: null

    // [{ name, key, model, width, height, rate, x, y, scale, transform, mm, modes }], width and height as the panel has them,
    // mm: { w, h } as it stands on the desk, null when the screen does not tell
    readonly property var list: Screens.listOf([...Hypr.monitors.values].filter(m => m.lastIpcObject?.width > 0 && m.name !== "FALLBACK").sort((a, b) => a.id - b.id).map(m => m.lastIpcObject), root.sums)

    // Connector -> checksum of the EDID, only for screens without a serial of their own (ticket 34 fills it)
    property var sums: ({})
    onSumsChanged: Qt.callLater(root.restore)

    function has(key: string): bool {
        return Boolean(Screens.keptFor(root.stored.screens, key));
    }

    // Seconds left to answer; 0: nothing to answer
    property int left: 0
    readonly property bool asking: root.left > 0
    // { screens: { key: {...} }, main: key, sets: { keys of the screens together: { main, screens } },
    //   options: {...}, panelOff: name while the lid is closed, before: [...] while asking }
    readonly property alias stored: store.stored

    // The screens that are here now, as one name: what was kept for these goes first
    readonly property string setKey: root.list.map(s => s.key).sort().join(" + ")

    readonly property string main: Screens.mainOf(root.list, [root.stored.sets?.[root.setKey]?.main, root.stored.main], root.lidClosed) || (Quickshell.screens[0]?.name ?? "")
    // What the taskbar kept before there was one main screen for everything; taken over once
    property string formerMain: ""
    readonly property bool lidClosed: PowerManager.lidClosed

    // tokens.holdWindows of the style; hypr/profiles says the same to the compositor
    property bool styleHolds: true
    readonly property var defaults: ({
            popups: "main", // notifications and volume: "main", "focus" (where I am working) or "all"
            hold: root.styleHolds, // a dragged window sticks at the edge between two screens
            remember: true // programs open on the screen where they were closed
        })

    // Big numbers on the screens for a moment
    property bool identifying: false

    function setMain(name: string): void {
        const s = root.list.find(s => s.name === name);
        if (!s || name === root.main)
            return;
        const sets = Object.assign({}, root.stored.sets);
        sets[root.setKey] = Object.assign({}, sets[root.setKey], { main: s.key });
        root.write(Object.assign({}, root.stored, { main: s.key, sets }));
    }

    function get(key: string): var {
        const value = root.stored.options?.[key];
        return typeof value === typeof root.defaults[key] ? value : root.defaults[key];
    }

    function set(key: string, value: var): void {
        if (key in root.defaults && typeof value === typeof root.defaults[key])
            root.write(Object.assign({}, root.stored, { options: Object.assign({}, root.stored.options, { [key]: value }) }));
    }

    // Notifications, volume and brightness on this screen?
    function shows(name: string): bool {
        const where = root.get("popups");
        if (where === "all")
            return true;
        const focused = where === "focus" ? Hypr.focusedMonitor?.name ?? "" : "";
        return name === (focused || root.main);
    }

    function identify(): void {
        root.identifying = true;
        numbers.restart();
    }

    // Lid closed next to another screen: the panel goes dark and its windows go there
    function followLid(): void {
        const panel = root.list.find(s => Screens.isPanel(s.name));
        if (root.lidClosed && root.free && !root.asking && panel && root.list.length > 1) {
            root.write(Object.assign({}, root.stored, { panelOff: panel.name }));
            root.send(`hl.monitor({ output = ${Hypr.luaString(panel.name)}, disabled = true })`);
        } else if (root.stored.panelOff && (!root.lidClosed || root.list.length === 0)) {
            const name = root.stored.panelOff;
            const next = Object.assign({}, root.stored);
            delete next.panelOff;
            root.write(next);
            root.send(`hl.monitor({ output = ${Hypr.luaString(name)}, disabled = false, mode = "preferred", position = "auto", scale = "auto" })`);
        }
    }

    onLidClosedChanged: atRest.restart()

    // What a page offers for a screen: [{ text, value }], and pick() to try one

    function resolutions(s: var): var {
        const seen = [];
        for (const m of [...(s?.modes ?? [])].sort((a, b) => b.width * b.height - a.width * a.height || b.width - a.width)) {
            const text = `${m.width} × ${m.height}`;
            if (!seen.some(o => o.text === text))
                seen.push({ text, value: `${m.width}x${m.height}` });
        }
        return seen;
    }

    function rates(s: var): var {
        const all = (s?.modes ?? []).filter(m => m.width === s.width && m.height === s.height).sort((a, b) => b.rate - a.rate);
        return all.map(m => ({
                    text: Tr.tr("%1 Hz").arg(Math.round(m.rate * 100) / 100),
                    value: m.rate
                }));
    }

    function scales(s: var): var {
        if (!s)
            return [];
        const list = Screens.scalesFor(s);
        if (!list.some(v => Math.abs(v - s.scale) < 0.005))
            list.push(s.scale);
        return list.sort((a, b) => a - b).map(v => ({
                    text: `${Math.round(v * 100)}%`,
                    value: v
                }));
    }

    readonly property var turns: [
        { text: Tr.tr("Landscape"), value: 0 },
        { text: Tr.tr("Portrait"), value: 1 },
        { text: Tr.tr("Landscape (flipped)"), value: 2 },
        { text: Tr.tr("Portrait (flipped)"), value: 3 }
    ]

    // The offered value that is in use now
    function current(s: var, what: string): var {
        if (what === "resolution")
            return s ? `${s.width}x${s.height}` : "";
        if (what === "rate")
            return s?.rate ?? 0;
        if (what === "scale")
            return root.scales(s).find(o => Math.abs(o.value - s.scale) < 0.005)?.value ?? 1;
        return s?.transform ?? 0;
    }

    function pick(s: var, what: string, value: var, first: string): void {
        const part = {};
        if (what === "resolution") {
            const [width, height] = value.split("x").map(Number);
            const fit = s.modes.filter(m => m.width === width && m.height === height);
            // The rate in use if this resolution has it, else its fastest
            const mode = fit.find(m => Math.abs(m.rate - s.rate) < 0.5) ?? fit.sort((a, b) => b.rate - a.rate)[0];
            Object.assign(part, mode);
        } else {
            part[what === "orientation" ? "transform" : what] = value;
        }
        root.change({ [s.name]: part }, first);
    }

    // Screens as they are drawn on a page: moved() gives them with one put elsewhere, place() tries them
    readonly property var sized: root.list.map(s => Object.assign({}, s, Screens.size(s)))

    function moved(screens: var, name: string, x: real, y: real): var {
        const stays = name === root.main ? root.list.find(s => s.name !== name)?.name ?? name : root.main;
        return Screens.settle(screens.map(s => s.name === name ? Object.assign({}, s, { x, y }) : s), stays);
    }

    function place(screens: var): void {
        const parts = {};
        for (const s of screens)
            parts[s.name] = { x: s.x, y: s.y };
        root.change(parts, root.main);
    }

    property bool sent: false

    function send(lua: string): void {
        root.sent = true;
        Hypr.extras.message(`eval ${lua}`);
    }

    function apply(screens: var): void {
        const lines = screens.map(s => `hl.monitor({ output = ${Hypr.luaString(s.name)}, mode = ${Hypr.luaString(`${s.width}x${s.height}@${Number(s.rate).toFixed(3)}`)}, position = ${Hypr.luaString(`${s.x}x${s.y}`)}, scale = ${s.scale}, transform = ${s.transform} })`);
        if (lines.length === 0)
            return;
        root.send(lines.join(" "));
    }

    // Try a change. parts: { name: { width, height, rate, scale, transform, x, y } }, any of them
    function change(parts: var, first: string): void {
        if (!root.free || root.asking || root.list.length === 0)
            return;
        root.write(Object.assign({}, root.stored, { before: root.list }));
        root.left = 15;
        root.apply(Screens.settle(root.list.map(s => Screens.changed(s, parts[s.name])), first));
    }

    // A change that nobody is asked about
    function adopt(parts: var, first: string): void {
        if (!root.free || root.asking || root.list.length === 0)
            return;
        const next = Screens.settle(root.list.map(s => Screens.changed(Object.assign({}, s, root.keptHere(s)), parts[s.name])), first);
        root.apply(next);
        root.remember(next);
    }

    function ownRate(s: var): real {
        const held = root.slowed;
        return held && held.name === s.name && held.size === `${s.width}x${s.height}` && Math.abs(s.rate - held.set) < 0.5 ? held.was : s.rate;
    }

    function keep(): void {
        if (!root.asking)
            return;
        root.left = 0;
        root.remember(root.list);
    }

    function remember(list: var): void {
        const screens = Object.assign({}, root.stored.screens);
        const here = {};
        for (const s of list)
            here[s.key] = { width: s.width, height: s.height, rate: root.ownRate(s), x: s.x, y: s.y, scale: s.scale, transform: s.transform };
        const sets = Object.assign({}, root.stored.sets);
        sets[root.setKey] = Object.assign({}, sets[root.setKey], { screens: here });
        const next = Object.assign({}, root.stored, { screens: Object.assign(screens, here), sets });
        delete next.before;
        root.write(next);
    }

    function revert(): void {
        const before = root.stored.before ?? [];
        root.left = 0;
        const next = Object.assign({}, root.stored);
        delete next.before;
        root.write(next);
        root.apply(before.filter(s => root.list.some(n => n.name === s.name)));
    }

    function keptHere(s: var): var {
        return Screens.keptFor(root.stored.sets?.[root.setKey]?.screens, s.key) ?? Screens.keptFor(root.stored.screens, s.key);
    }

    // What was kept, for the screens that are here now
    function restore(): void {
        if (root.asking || !root.free)
            return;
        if (!root.list.some(s => root.keptHere(s)))
            return;
        const next = Screens.settle(root.list.map(s => Object.assign({}, s, root.keptHere(s))), root.main);
        if (next.some(s => !Screens.same(s, root.list.find(n => n.name === s.name))))
            root.apply(next);
    }

    function modeLines(mode: string): string {
        const lines = root.arrangement.map(m => {
            const isFirst = m.output === root.first;
            const off = (mode === "first" && !isFirst) || (mode === "second" && isFirst);
            const mirror = mode === "duplicate" && !isFirst ? root.first : "";
            return { off, line: `hl.monitor({ output = ${Hypr.luaString(m.output)}, disabled = ${off}, mode = ${Hypr.luaString(m.mode)}, position = ${Hypr.luaString(m.position)}, scale = ${m.scale}, transform = ${m.transform}, mirror = ${Hypr.luaString(mirror)} })` };
        });
        // First on, then off: there is always one screen
        return lines.sort((a, b) => Number(a.off) - Number(b.off)).map(l => l.line).join(" ");
    }

    function guard(back: string): string {
        return `local ok, d = pcall(require, "hyprland.displays") if ok then d.trial(${back === "" ? "" : `18, function() ${back} end`}) end`;
    }

    function project(mode: string): bool {
        if (mode === root.mode || !root.modes.includes(mode) || root.outputs.length < 2)
            return false;
        if (root.arrangement.length === 0) {
            root.mainBefore = root.main;
            root.setBefore = root.setKey;
            root.arrangement = [...Hypr.monitors.values].filter(m => m.name !== "FALLBACK").sort((a, b) => a.id - b.id).map(m => {
                const o = m.lastIpcObject;
                return { output: m.name, mode: `${o.width}x${o.height}@${Number(o.refreshRate).toFixed(3)}`, position: `${o.x}x${o.y}`, scale: o.scale, transform: o.transform };
            });
        }
        Hypr.extras.message(`eval ${root.guard(root.trying ? root.modeLines(root.modeBefore) : "")} ${root.modeLines(mode)}`);
        root.mode = mode;
        if (mode === "extend")
            root.arrangement = [];
        root.noteMode();
        return true;
    }

    function noteMode(): void {
        const next = Object.assign({}, root.stored);
        delete next.project;
        if (root.mode !== "extend")
            next.project = { session: root.session, mode: root.mode, main: root.mainBefore, set: root.setBefore, arrangement: root.arrangement, back: root.trying ? root.modeBefore : "" };
        if (next.project || root.stored.project)
            root.write(next);
    }

    function takeMode(): void {
        if (root.taken)
            return;
        root.taken = true;
        const kept = root.stored.project;
        if (!kept)
            return;
        if (kept.session !== root.session || !root.modes.includes(kept.mode) || !Array.isArray(kept.arrangement)) {
            root.noteMode();
            return;
        }
        root.mainBefore = String(kept.main ?? "");
        root.setBefore = String(kept.set ?? "");
        root.arrangement = kept.arrangement;
        root.mode = kept.mode;
        if (kept.back)
            root.project(kept.back);
        else
            root.lookPulled();
    }

    function tryMode(mode: string): void {
        if (root.trying || root.asking)
            return;
        root.panelDone();
        if (mode === root.mode || root.outputs.length < 2)
            return;
        root.modeBefore = root.mode;
        root.keepLit = false;
        root.modeLeft = mode === "extend" ? 0 : 15;
        if (!root.project(mode))
            root.modeLeft = 0;
        else if (!root.trying)
            root.modeKept(root.setBefore, mode);
    }

    function keepMode(): void {
        if (!root.trying)
            return;
        root.modeLeft = 0;
        Hypr.extras.message(`eval ${root.guard("")}`);
        root.noteMode();
        root.modeKept(root.setBefore, root.mode);
        root.panelDone();
    }

    function dropMode(): void {
        if (!root.trying)
            return;
        root.project(root.modeBefore);
        root.endTrial();
    }

    function endTrial(): void {
        root.modeLeft = 0;
        Hypr.extras.message(`eval ${root.guard("")}`);
        root.noteMode();
        root.panelDone();
    }

    function allOn(): void {
        root.project("extend");
        if (root.trying)
            root.endTrial();
    }

    function beginChoice(): void {
        root.choice = root.modes.indexOf(root.mode);
    }

    function step(by: int): void {
        if (root.trying)
            root.keepLit = !root.keepLit;
        else if (root.outputs.length > 1)
            root.choice = (root.choice + by + root.modes.length) % root.modes.length;
    }

    function pressed(event: var): bool {
        if ([Qt.Key_Right, Qt.Key_Down, Qt.Key_Tab].includes(event.key) || (event.key === Qt.Key_P && !root.trying))
            root.step(1);
        else if ([Qt.Key_Left, Qt.Key_Up, Qt.Key_Backtab].includes(event.key))
            root.step(-1);
        else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            if (event.isAutoRepeat)
                return true;
            if (!root.trying)
                root.tryMode(root.modes[root.choice]);
            else if (root.keepLit)
                root.keepMode();
            else
                root.dropMode();
        } else if (event.key === Qt.Key_Escape) {
            if (root.trying)
                root.dropMode();
            else
                root.panelDone();
        } else
            return false;
        return true;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.asking || root.trying
        onTriggered: {
            if (root.left === 1)
                root.revert();
            else if (root.modeLeft === 1)
                root.dropMode();
            else if (root.asking)
                root.left--;
            else
                root.modeLeft--;
        }
    }

    // Switched off by us or pulled out? The compositor still lists the first kind
    function lookPulled(): void {
        Hypr.extras.batchRequest(["j/monitors all"], all => {
            const here = [...(all ?? [])].map(o => o.name);
            if (!root.free && here.length > 0 && root.arrangement.some(m => !here.includes(m.output)))
                root.allOn();
        });
    }

    function write(data: var): void {
        store.put(data);
    }

    // The screens of a dock come one after the other, and nobody says which is the last
    Timer {
        id: atRest

        interval: 800
        onTriggered: {
            root.sent = false;
            // The shell ended before the answer: that is a no
            if (root.stored.before && !root.asking)
                root.revert();
            else
                root.restore();
            if (root.formerMain !== "" && !root.stored.main)
                root.setMain(root.formerMain);
            root.followLid();
            if (root.sent)
                answer.restart();
            else
                Hypr.screensPlaced();
        }
    }

    // Hyprland is silent when it takes a wanted mode as the one it has: Hyprland, MonitorRuleManager.cpp, COMPARISON_FULL_MATCH
    Timer {
        id: answer

        interval: 1000
        onTriggered: Hypr.screensPlaced()
    }

    Timer {
        id: numbers

        interval: 3000
        onTriggered: root.identifying = false
    }

    Variants {
        model: root.identifying ? Quickshell.screens : []

        DisplayNumber {
            number: root.list.findIndex(s => s.name === screen.name) + 1
        }
    }

    Connections {
        target: Hypr

        function onScreensChanged(): void {
            if (answer.running) {
                answer.stop();
                Hypr.screensPlaced();
            }
        }

        function onConfigReloaded(): void {
            root.modeLeft = 0;
            root.mode = "extend";
            root.arrangement = [];
            root.noteMode();
            root.panelDone();
            Hyprland.refreshMonitors();
            atRest.restart();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "monitorremoved" && !root.free) {
                const name = event.data.trim();
                if (root.mode === "second" ? name === root.first : name !== root.first)
                    root.lookPulled();
                else
                    root.allOn();
            }
            if (event.name === "monitoradded" || event.name === "monitorremoved")
                atRest.restart();
        }
    }

    Kept {
        id: store

        name: "displays"
        folder: Paths.state
        onSaved: Hypr.extras.message('eval local ok, d = pcall(require, "hyprland.displays"); if ok then d.read() end')
        onRead: {
            if (root.asking)
                return;
            root.takeMode();
            atRest.restart();
        }
    }
}
