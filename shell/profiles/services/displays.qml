// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import qs.services
import qs.utils

// Resolution, rate, scale, orientation and place of the screens. A change is tried at once and goes
// back by itself after 15 seconds, unless keep() is called; kept ones are in STATE/displays.json,
// per monitor description. hypr/hyprland.lua reads that file at login. No file of the user is written.
Scope {
    id: root

    // While screens are duplicated or off (projecting), nothing here can be changed
    property bool free: true

    // [{ name, key, model, width, height, rate, x, y, scale, transform, modes }], width and height as the panel has them
    readonly property var list: {
        const all = [...Hypr.monitors.values].filter(m => m.lastIpcObject?.width > 0).sort((a, b) => a.id - b.id);
        return all.map(m => {
            const o = m.lastIpcObject;
            const text = String(o.description ?? "");
            const twins = all.filter(n => n.lastIpcObject.description === o.description).length > 1;
            return {
                name: m.name,
                key: text === "" || twins ? m.name : `desc:${text}`,
                model: String(o.model ?? ""),
                width: o.width,
                height: o.height,
                rate: Number(o.refreshRate),
                x: o.x,
                y: o.y,
                scale: Number(o.scale),
                transform: Number(o.transform ?? 0),
                modes: root.modesOf(o)
            };
        });
    }

    // Seconds left to answer; 0: nothing to answer
    property int left: 0
    readonly property bool asking: root.left > 0
    property var stored: ({}) // { screens: { key: {...} }, before: [...] while asking }

    function modesOf(o: var): var {
        const out = [];
        for (const text of [`${o.width}x${o.height}@${o.refreshRate}`, ...(o.availableModes ?? [])]) {
            const m = String(text).match(/^(\d+)x(\d+)@([\d.]+)/);
            if (m && !out.some(n => n.width === Number(m[1]) && n.height === Number(m[2]) && Math.abs(n.rate - Number(m[3])) < 0.02))
                out.push({ width: Number(m[1]), height: Number(m[2]), rate: Number(m[3]) });
        }
        return out;
    }

    // Room a screen takes on the desk
    function size(s: var): var {
        const w = Math.round(s.width / s.scale);
        const h = Math.round(s.height / s.scale);
        return s.transform % 2 ? { w: h, h: w } : { w, h };
    }

    // Hyprland takes only scales in steps of 1/120 that leave whole pixels: the nearest one to each of Windows
    function scalesFor(s: var): var {
        const out = [];
        for (const wanted of [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 3, 3.5]) {
            let best = 0;
            for (let n = Math.ceil(wanted * 111); n <= wanted * 129; n++) {
                if (s.width * 120 % n === 0 && s.height * 120 % n === 0 && Math.abs(n - wanted * 120) < Math.abs(best - wanted * 120))
                    best = n;
            }
            const scale = best / 120;
            if (best > 0 && !out.includes(scale) && Math.min(s.width, s.height) / scale >= 480)
                out.push(scale);
        }
        return out;
    }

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
        const list = root.scalesFor(s);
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

    // Screens side by side: none over another, none apart. The main one stays, the others move as little as they can
    function settle(screens: var, first: string): var {
        const near = 40; // edges this close get level
        const placed = [];
        const rest = screens.map(s => Object.assign({}, s, root.size(s)));
        rest.sort((a, b) => Number(b.name === first) - Number(a.name === first));
        while (rest.length > 0) {
            const gap = s => Math.min(...placed.map(p => Math.hypot(Math.max(0, p.x - s.x - s.w, s.x - p.x - p.w), Math.max(0, p.y - s.y - s.h, s.y - p.y - p.h))));
            if (placed.length > 0)
                rest.sort((a, b) => gap(a) - gap(b));
            const s = rest.shift();
            let best = null;
            for (const p of placed) {
                const along = (at, own, from, long) => {
                    const v = Math.max(from - own + 80, Math.min(from + long - 80, at));
                    const level = [from, from + long - own].find(e => Math.abs(e - v) <= near);
                    return Math.round(level ?? v);
                };
                const spots = [[p.x - s.w, along(s.y, s.h, p.y, p.h)], [p.x + p.w, along(s.y, s.h, p.y, p.h)], [along(s.x, s.w, p.x, p.w), p.y - s.h], [along(s.x, s.w, p.x, p.w), p.y + p.h]];
                for (const [x, y] of spots) {
                    const hits = placed.some(q => x < q.x + q.w && q.x < x + s.w && y < q.y + q.h && q.y < y + s.h);
                    const far = Math.hypot(x - s.x, y - s.y);
                    if (!hits && (best === null || far < best.far))
                        best = { x, y, far };
                }
            }
            if (best) {
                s.x = best.x;
                s.y = best.y;
            }
            placed.push(s);
        }
        const left = Math.min(...placed.map(s => s.x));
        const top = Math.min(...placed.map(s => s.y));
        return placed.map(s => Object.assign(s, { x: s.x - left, y: s.y - top }));
    }

    function apply(screens: var): void {
        const lines = screens.map(s => `hl.monitor({ output = ${Hypr.luaString(s.name)}, mode = ${Hypr.luaString(`${s.width}x${s.height}@${Number(s.rate).toFixed(3)}`)}, position = ${Hypr.luaString(`${s.x}x${s.y}`)}, scale = ${s.scale}, transform = ${s.transform} })`);
        if (lines.length === 0)
            return;
        Hypr.extras.message(`eval ${lines.join(" ")}`);
        again.count = 0;
        again.restart();
    }

    // Try a change. parts: { name: { width, height, rate, scale, transform, x, y } }, any of them
    function change(parts: var, first: string): void {
        if (!root.free || root.asking || root.list.length === 0)
            return;
        root.write(Object.assign({}, root.stored, { before: root.list }));
        root.left = 15;
        root.apply(root.settle(root.list.map(s => {
            const next = Object.assign({}, s, parts[s.name]);
            // Another resolution may not take the scale
            if ((next.width !== s.width || next.height !== s.height) && !root.scalesFor(next).some(v => Math.abs(v - next.scale) < 0.001))
                next.scale = 1;
            return next;
        }), first));
    }

    function keep(): void {
        if (!root.asking)
            return;
        root.left = 0;
        const screens = Object.assign({}, root.stored.screens);
        for (const s of root.list)
            screens[s.key] = { width: s.width, height: s.height, rate: s.rate, x: s.x, y: s.y, scale: s.scale, transform: s.transform };
        root.write({ screens });
    }

    function revert(): void {
        const before = root.stored.before ?? [];
        root.left = 0;
        root.write({ screens: root.stored.screens ?? {} });
        root.apply(before.filter(s => root.list.some(n => n.name === s.name)));
    }

    // What was kept, for the screens that are here now
    function restore(): void {
        if (root.asking || !root.free)
            return;
        const kept = root.stored.screens ?? {};
        if (!root.list.some(s => kept[s.key]))
            return;
        const next = root.settle(root.list.map(s => Object.assign({}, s, kept[s.key])), "");
        const same = (a, b) => ["width", "height", "x", "y", "transform"].every(k => a[k] === b[k]) && Math.abs(a.scale - b.scale) < 0.01 && Math.abs(a.rate - b.rate) < 0.1;
        if (next.some(s => !same(s, root.list.find(n => n.name === s.name))))
            root.apply(next);
    }

    function write(data: var): void {
        root.stored = data;
        store.setText(JSON.stringify(data, null, 2));
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.asking
        onTriggered: {
            if (root.left === 1)
                root.revert();
            else
                root.left--;
        }
    }

    // Hyprland says nothing when a mode or scale changes: look again
    Timer {
        id: again

        property int count: 0

        interval: 300
        repeat: true
        onTriggered: {
            Hyprland.refreshMonitors();
            if (++count >= 4)
                stop();
        }
    }

    Timer {
        id: settled

        interval: 800
        onTriggered: {
            // The shell ended before the answer: that is a no
            if (root.stored.before && !root.asking)
                root.revert();
            else
                root.restore();
        }
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            Hyprland.refreshMonitors();
            settled.restart();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "monitoradded")
                settled.restart();
        }
    }

    FileView {
        id: store

        path: `${Paths.state}/displays.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root.asking)
                return;
            try {
                const data = JSON.parse(text());
                if (data && typeof data === "object")
                    root.stored = data;
            } catch (e) {}
            settled.restart();
        }
    }
}
