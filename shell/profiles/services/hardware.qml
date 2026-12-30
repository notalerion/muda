// SPDX-License-Identifier: GPL-3.0-or-later
// What this computer is, its lights and its fans. What a device can and how it is reached: modules/devices (docs/DEVICES.md).
// Nothing is written to a light or a fan before the user has chosen something. The charge limit is in battery.qml.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // Given by whoever makes it
    property var tr: text => text
    property var launcher: command => Quickshell.execDetached(command)
    property string style: "default"
    property string accent: ""
    property bool locked: false
    property bool onBattery: false
    property bool lidClosed: false
    // Backup power: no light at all
    property bool low: false
    property var stylePalette: []
    // 0 to 1, below 0: not known
    property real volume: -1
    property real screenLevel: -1

    property bool ready: false
    property string error: ""
    // { kind: laptop or desktop, name, maker, family, product, board, battery, models: what the user may say it is }
    property var machine: ({ kind: "desktop", name: "", battery: false, models: [] })
    // [{ id, name, level: model, family, maker or generic, tried, note, source: muda or user, path }], the most exact first
    property var drivers: []
    property var keys: []
    property var keyboards: []
    // [{ id, name, kind, steps, now, hasLevel, scaled, zones: [{ id, name }], effects: [{ id, name, colors, speed, zones }], usable, why }]
    property var lights: []
    // { modes, mode, own: more than the power mode, curves: modes that have one, points, floor, fans: [{ name, rpm }], temps: [{ name, degrees }] }
    property var fans: ({ modes: [], mode: "", own: false, curves: [], points: 0, floor: [], fans: [], temps: [] })

    // What the user chose. curves: { mode: { fan: [[degrees, percent]] } }
    property var stored: ({})
    readonly property bool together: root.stored.together === true
    readonly property bool perStyle: root.stored.perStyle === true
    readonly property int darkAfter: Number(root.stored.darkAfter) || 0 // minutes, 0: never
    readonly property bool darkOnBattery: root.stored.darkOnBattery === true
    readonly property bool darkLocked: root.stored.darkLocked === true
    readonly property bool darkLid: root.stored.darkLid === true
    readonly property var looks: (root.perStyle ? root.stored.styles?.[root.style] : null) ?? root.stored.looks ?? ({})
    readonly property var curves: root.stored.curves ?? ({})
    readonly property bool dark: root.low || (root.darkAfter > 0 && idle.isIdle) || (root.darkOnBattery && root.onBattery) || (root.darkLocked && root.locked) || (root.darkLid && root.lidClosed)

    // The curves the device has in the mode that is on: { fan: points }
    property var deviceCurves: ({})
    // The last answer of add, check, share or use: { ok, text, path }
    property var answer: null
    readonly property bool asking: people.busy

    signal modeChanged(mode: string)
    signal lightChanged(level: real)

    readonly property var modeNames: ({ quiet: root.tr("Quiet"), balanced: root.tr("Balanced"), performance: root.tr("Performance") })
    readonly property string modeName: root.modeNames[root.fans.mode] ?? ""
    readonly property var palette: ["#ffffff", "#ff2a00", "#ff8c00", "#ffd000", "#00c853", "#00b4d8", "#1e3cff", "#8a2be2", "#ff3ea5"]

    // Names the kernel gives: "cpu fan", "cpu_fan", "fan1"
    function fanName(name: string): string {
        if (/cpu/i.test(name))
            return root.tr("Processor fan");
        if (/gpu/i.test(name))
            return root.tr("Graphics fan");
        const number = /^fan ?_?(\d+)$/i.exec(name)?.[1];
        return number ? root.tr("Fan %1").arg(number) : name;
    }

    // How well this computer is known, in words
    readonly property string knownText: {
        const best = root.drivers.find(d => d.level !== "generic");
        if (!root.ready)
            return "";
        if (!best)
            return root.tr("Not known by name: what the system offers everywhere works");
        if (best.source === "user")
            return root.tr("With your own device file");
        const how = best.level === "model" ? root.tr("This model is known") : root.tr("The maker is known, this model is not");
        return best.tried ? how : `${how}. ${root.tr("Not tried on a real one yet")}`;
    }

    // For pages of a style, which cannot import these files
    readonly property Component lightPicture: Component {
        LightPicture {
            hardware: root
        }
    }
    readonly property Component swatches: Component {
        LightSwatches {
            colors: root.palette
        }
    }
    readonly property Component colorField: Component {
        LightField {}
    }
    readonly property Component fanCurve: Component {
        FanCurve {
            hardware: root
        }
    }

    // --- Lights

    function lightOf(id: string): var {
        return root.lights.find(l => l.id === id) ?? null;
    }

    // What a light shows: { on, level, effect, color, color2, speed, zones, accent, palette, settings: { effect: { key: value } } }. effect "": nobody has chosen one here
    function look(id: string): var {
        const light = root.lightOf(id);
        const now = light?.now ?? null;
        const level = now === null ? 100 : Math.round(now * 100 / light.steps);
        return Object.assign({ on: level > 0, level: level || 100, effect: "", color: "#ffffff", color2: "#000000", speed: "med", zones: ({}), accent: false, palette: false, settings: ({}) }, root.looks[id] ?? {});
    }

    function shownColor(look: var): string {
        return look.accent && root.accent !== "" ? root.accent : look.color;
    }

    // One colour for each zone, or one for all: for a picture of it
    function picture(id: string): var {
        if (root.live[id])
            return root.live[id];
        const light = root.lightOf(id);
        const look = root.look(id);
        const zones = light?.places ?? [];
        const effect = (light?.effects ?? []).find(e => e.id === look.effect);
        const count = Math.max(1, zones.length);
        if (look.effect === "rainbow" || look.effect === "wave")
            return Array.from({ length: Math.max(4, count) }, (_, i) => Qt.hsva(i / Math.max(4, count), 0.85, 1, 1).toString());
        if (effect?.zones && !look.accent && Object.keys(look.zones).length > 0)
            return zones.map(z => look.zones[z.id] ?? look.color);
        return Array(count).fill(root.shownColor(look));
    }

    function change(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    function keepLooks(looks: var): void {
        if (root.perStyle)
            root.change({ styles: Object.assign({}, root.stored.styles, { [root.style]: looks }) });
        else
            root.change({ looks });
    }

    function setLook(id: string, part: var): void {
        const ids = root.together ? root.lights.filter(l => l.usable).map(l => l.id) : [id];
        const looks = Object.assign({}, root.looks);
        for (const each of ids) {
            const next = Object.assign(root.look(each), part);
            // Another light may not have this effect
            const effects = root.lightOf(each)?.effects ?? [];
            if (next.effect !== "" && !effects.some(e => e.id === next.effect))
                next.effect = effects.some(e => e.id === "static") ? "static" : "";
            looks[each] = next;
        }
        root.keepLooks(looks);
        root.show(ids);
    }

    function setZone(id: string, zone: string, color: string): void {
        const look = root.look(id);
        const zones = Object.assign({}, look.zones);
        zones[zone] = color;
        // The rest keeps the colour it has
        root.setLook(id, { zones, color: root.shownColor(look), effect: look.effect || "static", accent: false, palette: false, on: true });
    }

    // From the first to the last colour over the zones
    function setGradient(id: string, from: string, to: string): void {
        const all = root.lightOf(id)?.places ?? [];
        const zones = ({});
        all.forEach(z => zones[z.id] = root.mixed(from, to, all.length > 1 ? z.box[0] / (1 - z.box[2]) : 0));
        root.setLook(id, { zones, effect: "static", accent: false, on: true, color: from, color2: to });
    }

    // In linear light, or the middle gets muddy
    function mixed(from: string, to: string, part: real): string {
        const line = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        const back = v => v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055;
        const a = Qt.color(from);
        const b = Qt.color(to);
        const mix = (x, y) => back(line(x) + (line(y) - line(x)) * part);
        return Qt.rgba(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b), 1).toString();
    }

    // key: together, perStyle, darkAfter, darkOnBattery, darkLocked or darkLid
    function setOption(key: string, value: var): void {
        const before = Object.assign({}, root.looks);
        // From now on somebody else switches them: what they show now has to be known
        for (const light of root.lights) {
            if (light.usable && !before[light.id])
                before[light.id] = root.look(light.id);
        }
        const part = { [key]: value };
        if (key === "perStyle" && value)
            part.styles = Object.assign({}, root.stored.styles, { [root.style]: root.stored.styles?.[root.style] ?? before });
        else if (!root.perStyle)
            part.looks = before;
        root.change(part);
    }

    // --- Drawn effects: glow.py draws them, for the device and for the picture on the page

    // [{ id, name, colors, wide, usual, settings: [{ id, name, min, max, value, choices }] }]
    property var catalogue: []
    // A keyboard to draw: [[x, y, width, height]], 0 to 1
    property var board: []
    // The colours just now, while a page is open: { id: ["#rrggbb"] }
    property var live: ({})
    property int lightWatchers: 0
    property string keysWhy: ""

    // { keys, heat, volume, brightness, jobs, jobDone: colour, jobFailed: colour }
    readonly property var react: Object.assign({ keys: false, heat: false, volume: false, brightness: false, jobs: false, jobDone: "#00c853", jobFailed: "#ff2a00" }, root.stored.react)
    readonly property bool reacting: root.react.keys || root.react.heat || root.react.volume || root.react.brightness || root.react.jobs
    readonly property bool canDraw: root.lights.some(l => l.draws && l.usable)

    function effectOf(id: string): var {
        const wanted = root.look(id).effect;
        return root.lightOf(id)?.effects.find(e => e.id === wanted) ?? null;
    }

    // The device cannot show this by itself: the pictures come from here
    function drawnHere(id: string): bool {
        const light = root.lightOf(id);
        const look = root.look(id);
        const effect = root.effectOf(id);
        if (!light?.draws || !light.usable || !effect || !look.on || root.dark)
            return false;
        const own = !look.accent && !look.palette && Object.keys(look.zones).length > 0;
        return Boolean(effect.drawn) || root.reacting || (look.palette && effect.colors > 0) || (own && (light.keys || !effect.zones));
    }

    function colorsOf(look: var): var {
        return look.palette && root.stylePalette.length > 1 ? root.stylePalette : [root.shownColor(look), look.color2];
    }

    function settingOf(id: string, setting: var): var {
        const look = root.look(id);
        return look.settings[look.effect]?.[setting.id] ?? setting.value;
    }

    function setSetting(id: string, setting: string, value: var): void {
        const look = root.look(id);
        root.setLook(id, { settings: Object.assign({}, look.settings, { [look.effect]: Object.assign({}, look.settings[look.effect], { [setting]: value }) }) });
    }

    function chooseEffect(id: string, effect: string): void {
        const usual = root.lightOf(id)?.effects.find(e => e.id === effect)?.usual ?? [];
        root.setLook(id, Object.assign({ effect, on: true }, usual.length > 1 ? { color: usual[0], color2: usual[1], zones: ({}), accent: false, palette: false } : {}));
    }

    // source: own, accent or palette
    function setSource(id: string, source: string): void {
        root.setLook(id, { accent: source === "accent", palette: source === "palette", zones: ({}) });
    }

    function setReact(key: string, value: var): void {
        const light = root.keyLight() ?? root.lights.find(l => l.draws);
        if (value === true && light && root.look(light.id).effect === "")
            root.setLook(light.id, { effect: "static", on: true });
        root.change({ react: Object.assign({}, root.stored.react, { [key]: value }) });
        root.show(Object.keys(root.looks));
    }

    readonly property var presets: [
        { name: root.tr("Ocean"), effect: "tide", color: "#00a0ff", color2: "#001030" },
        { name: root.tr("Sunset"), effect: "blend", color: "#ff5a00", color2: "#8a2be2" },
        { name: root.tr("Northern lights"), effect: "aurora", color: "#00ff9c", color2: "#5a2bff" },
        { name: root.tr("Embers"), effect: "ember", color: "#ff5a00", color2: "#a00000" },
        { name: root.tr("Night sky"), effect: "stars", color: "#cfe4ff", color2: "#02051a" },
        { name: root.tr("Red"), effect: "static", color: "#ff0000", color2: "#000000" },
        { name: root.tr("White"), effect: "static", color: "#ffffff", color2: "#000000" }
    ]

    function presetsFor(id: string): var {
        const effects = root.lightOf(id)?.effects ?? [];
        return root.presets.filter(p => effects.some(e => e.id === p.effect));
    }

    function usePreset(id: string, preset: var): void {
        root.setLook(id, { effect: preset.effect, color: preset.color, color2: preset.color2, zones: ({}), accent: false, palette: false, on: true });
    }

    // Profiles: what all lights show, under a name
    readonly property var profiles: root.stored.profiles ?? []
    readonly property string profile: root.profiles.find(p => JSON.stringify(p.looks) === JSON.stringify(root.looks))?.name ?? ""

    function saveProfile(name: string): void {
        const called = name.trim().slice(0, 40);
        if (called === "")
            return;
        const looks = Object.assign({}, root.looks);
        for (const light of root.lights) {
            if (light.usable && !looks[light.id])
                looks[light.id] = root.look(light.id);
        }
        root.keepLooks(looks);
        const entry = { name: called, looks };
        root.change({ profiles: root.profiles.some(p => p.name === called) ? root.profiles.map(p => p.name === called ? entry : p) : [...root.profiles, entry] });
    }

    function useProfile(name: string): void {
        const chosen = root.profiles.find(p => p.name === name);
        if (!chosen)
            return;
        root.keepLooks(chosen.looks);
        root.show(Object.keys(chosen.looks));
    }

    function dropProfile(name: string): void {
        root.change({ profiles: root.profiles.filter(p => p.name !== name) });
    }

    function nextProfile(): void {
        if (root.profiles.length === 0)
            return;
        const next = root.profiles[(root.profiles.findIndex(p => p.name === root.profile) + 1) % root.profiles.length];
        root.useProfile(next.name);
        root.tell(root.tr("Light profile"), next.name, "keyboard-brightness");
    }

    readonly property bool glowNeeded: root.started && root.lights.some(l => root.look(l.id).effect !== "" && (root.lightWatchers > 0 || root.drawnHere(l.id)))
    readonly property string glowState: !root.glowNeeded ? "" : JSON.stringify({
        show: root.lightWatchers > 0,
        react: { keys: root.react.keys && !root.locked, heat: root.react.heat },
        lights: root.lights.filter(l => root.look(l.id).effect !== "" && (root.lightWatchers > 0 || root.drawnHere(l.id))).map(l => {
            const look = root.look(l.id);
            return {
                id: l.id,
                drive: root.drawnHere(l.id),
                scale: l.scaled ? look.level / 100 : 1,
                look: { effect: look.effect, colors: root.colorsOf(look), zones: look.accent || look.palette ? {} : look.zones, settings: look.settings[look.effect] ?? {}, speed: look.speed }
            };
        })
    })

    onGlowStateChanged: {
        if (root.glowState !== "")
            root.toGlow(root.glowState);
    }
    onGlowNeededChanged: {
        if (root.glowNeeded) {
            linger.stop();
            glow.running = true;
        } else {
            linger.restart();
        }
    }

    function toGlow(line: string): void {
        if (glow.running)
            glow.write(line + "\n");
    }

    function bar(level: real): void {
        if (root.started && level >= 0)
            root.toGlow(JSON.stringify({ bar: level, color: root.accent || "#ffffff" }));
    }

    onVolumeChanged: {
        if (root.react.volume)
            root.bar(root.volume);
    }
    onScreenLevelChanged: {
        if (root.react.brightness)
            root.bar(root.screenLevel);
    }

    function jobEnded(ok: bool): void {
        if (root.react.jobs)
            root.toGlow(JSON.stringify({ job: ok ? root.react.jobDone : root.react.jobFailed }));
    }

    function watchLights(on: bool): void {
        root.lightWatchers = Math.max(0, root.lightWatchers + (on ? 1 : -1));
        if (root.lightWatchers === 0)
            root.live = {};
    }

    function glowSaid(line: string): void {
        let said;
        try {
            said = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (said.frame) {
            const next = Object.assign({}, root.live);
            for (const id of Object.keys(said.frame))
                next[id] = said.frame[id].match(/.{6}/g).map(c => "#" + c);
            root.live = next;
        } else if (said.keys !== undefined) {
            root.keysWhy = said.keys;
        } else if (said.failed) {
            root.error = said.error;
            // It will never take pictures: do not offer what needs them
            if (/unknown ?(method|interface|object)|not ?supported/i.test(said.error))
                root.refuse(said.failed, "*");
        }
    }

    // What the device itself was last told to show
    property var applied: ({})
    property var waiting: ({})
    property bool started: false

    // Not at once: a slider that moves would write many times, and some devices keep each one on disk
    function show(ids: var): void {
        for (const id of ids)
            root.waiting[id] = true;
        soon.restart();
    }

    function showNow(levelOnly: bool): void {
        const ids = Object.keys(root.waiting);
        root.waiting = {};
        for (const id of ids) {
            const light = root.lightOf(id);
            if (!light?.usable)
                continue;
            const look = root.look(id);
            const sent = Object.assign({}, look, { color: root.shownColor(look) });
            if (look.accent)
                sent.zones = {};
            const drawn = root.drawnHere(id);
            if (root.dark)
                sent.on = false;
            // Pictures lie over a colour that stands still. It is written once, not with each change
            if (drawn && root.applied[id] === "static" && light.scaled)
                continue;
            if (drawn)
                sent.effect = root.applied[id] === "static" ? "" : "static";
            // The device remembers its effect: only the light goes on again
            else if (levelOnly && !light.scaled)
                sent.effect = "";
            if (drawn)
                sent.zones = {};
            if (sent.effect !== "" && sent.on)
                root.applied[id] = drawn || light.scaled && root.dark ? "static" : sent.effect;
            else if (light.scaled && !sent.on)
                root.applied[id] = "";
            helper.call(["light", id, JSON.stringify(sent)], said => {
                root.error = said.ok ? "" : said.error;
                if (said.unsupported)
                    root.refuse(id, said.unsupported);
                if (drawn)
                    root.toGlow('{"again":true}');
            }, null);
        }
    }

    // This device does not have the effect although its kind does: it is not offered again
    function refuse(id: string, effect: string): void {
        const all = Object.assign({}, root.stored.unsupported);
        all[id] = [...new Set([...(all[id] ?? []), effect])];
        root.change({ unsupported: all });
        root.trim();
        root.error = root.tr("This device does not have that effect.");
        root.setLook(id, { effect: "static" });
    }

    function trim(): void {
        root.lights = root.lights.map(l => {
            const not = root.stored.unsupported?.[l.id] ?? [];
            const own = l.effects.filter(e => !e.drawn && !not.includes(e.id));
            const draws = l.draws && !not.includes("*");
            const more = !draws ? [] : root.catalogue.filter(e => !own.some(o => o.id === e.id) && (!e.wide || l.places.length > 1));
            return Object.assign({}, l, { draws, effects: [...own, ...more.map(e => Object.assign({ drawn: true, speed: false, zones: true }, e))] });
        });
    }

    function restore(): void {
        root.applied = {};
        if (root.started)
            root.show(Object.keys(root.looks));
    }

    onDarkChanged: {
        if (!root.started)
            return;
        for (const id of Object.keys(root.looks))
            root.waiting[id] = true;
        root.showNow(true);
    }
    onAccentChanged: {
        if (root.started)
            root.show(Object.keys(root.looks).filter(id => root.looks[id].accent));
    }
    onStyleChanged: {
        if (root.started && root.perStyle)
            root.restore();
    }

    // For a key: the first keyboard, else the first light with steps
    function keyLight(): var {
        const able = root.lights.filter(l => l.usable && l.hasLevel);
        return able.find(l => l.kind === "keyboard") ?? able[0] ?? null;
    }

    function stepLight(by: int): void {
        const light = root.keyLight();
        if (!light)
            return;
        const look = root.look(light.id);
        const steps = Math.min(light.steps, 10);
        const at = look.on ? Math.round(look.level * steps / 100) : 0;
        const next = Math.max(0, Math.min(steps, at + by));
        root.setLook(light.id, next === 0 ? { on: false } : { on: true, level: Math.round(next * 100 / steps) });
        root.sayLight(next * 100 / steps);
    }

    function toggleLight(): void {
        const light = root.keyLight();
        if (!light)
            return;
        const look = root.look(light.id);
        root.setLook(light.id, { on: !look.on });
        root.sayLight(look.on ? 0 : look.level);
    }

    function stepEffect(by: int): void {
        const light = root.keyLight();
        const effects = light?.effects ?? [];
        if (effects.length === 0)
            return;
        const at = effects.findIndex(e => e.id === root.look(light.id).effect);
        const next = effects[(Math.max(at, by > 0 ? -1 : 0) + by + effects.length) % effects.length];
        // An effect in the dark would not be seen
        root.chooseEffect(light.id, next.id);
        root.tell(light.name, root.tr(next.name), "keyboard-brightness");
    }

    function sayLight(level: real): void {
        root.lightChanged(level);
        root.tell(root.tr("Keyboard light"), level > 0 ? `${Math.round(level)} %` : root.tr("Off"), "keyboard-brightness");
    }

    // --- Fans

    function setFanMode(mode: string): void {
        if (!root.fans.modes.includes(mode))
            return;
        const before = root.fans.mode;
        root.fans = Object.assign({}, root.fans, { mode });
        helper.call(["mode", mode], said => {
            root.error = said.ok ? "" : said.error;
            if (!said.ok) {
                root.fans = Object.assign({}, root.fans, { mode: before });
                root.tell(root.tr("Fan mode"), said.error, "dialog-warning");
            }
            root.readCurves();
        }, null);
    }

    function stepFanMode(by: int): void {
        const modes = root.fans.modes;
        if (modes.length === 0)
            return;
        const next = modes[(Math.max(0, modes.indexOf(root.fans.mode)) + by + modes.length) % modes.length];
        root.setFanMode(next);
        root.sayMode(next);
    }

    function nextFanMode(): void {
        root.stepFanMode(1);
    }

    function sayMode(mode: string): void {
        root.modeChanged(mode);
        root.tell(root.tr("Fan mode"), root.modeNames[mode] ?? mode, "power-profile-" + (mode === "quiet" ? "power-saver" : mode));
    }

    function readCurves(): void {
        if (root.fans.curves.length > 0) {
            helper.call(["curves"], said => {
                if (said.ok)
                    root.deviceCurves = said.fans;
            }, null);
        }
    }

    // Percent below which this point must not go, as devices.py has it: enough until the next point
    function least(points: var, index: int): int {
        const until = index + 1 < points.length ? points[index + 1][0] : 100;
        const floor = root.fans.floor;
        if (floor.length === 0 || until < floor[0][0])
            return 0;
        for (let i = 1; i < floor.length; i++) {
            if (until < floor[i][0])
                return Math.ceil(floor[i - 1][1] + (floor[i][1] - floor[i - 1][1]) * (until - floor[i - 1][0]) / (floor[i][0] - floor[i - 1][0]));
        }
        return 100;
    }

    // Never falls, never under the floor
    function safe(points: var): var {
        let before = 0;
        return points.map((p, i) => {
            before = Math.max(before, root.least(points, i), Math.min(100, Math.round(p[1])));
            return [p[0], before];
        });
    }

    readonly property var strongCurve: [[30, 25], [45, 35], [55, 50], [62, 62], [70, 78], [78, 92], [85, 100], [95, 100]]
    readonly property var fanNames: Object.keys(root.deviceCurves)

    // "automatic", "cooler" or "own"
    function curveKind(mode: string): string {
        const kept = root.curves[mode];
        if (!kept)
            return "automatic";
        return Object.keys(kept).every(f => JSON.stringify(kept[f]) === JSON.stringify(root.safe(root.strongCurve))) ? "cooler" : "own";
    }

    function curve(mode: string, fan: string): var {
        return root.curves[mode]?.[fan] ?? (mode === root.fans.mode ? root.deviceCurves[fan] : null) ?? root.strongCurve;
    }

    function setCurveKind(mode: string, kind: string): void {
        const all = Object.assign({}, root.curves);
        if (kind === "automatic") {
            delete all[mode];
        } else {
            const names = root.fanNames.length > 0 ? root.fanNames : ["cpu", "gpu"];
            all[mode] = {};
            for (const fan of names)
                all[mode][fan] = root.safe(kind === "cooler" ? root.strongCurve : root.curve(mode, fan));
            // Else it would be called cooler again
            if (kind === "own" && JSON.stringify(all[mode][names[0]]) === JSON.stringify(root.safe(root.strongCurve)))
                all[mode][names[0]][0][1] = Math.max(0, all[mode][names[0]][0][1] - 5);
        }
        root.change({ curves: all });
        root.holdCurves();
    }

    function setCurve(mode: string, fan: string, points: var): void {
        const all = Object.assign({}, root.curves);
        all[mode] = Object.assign({}, all[mode], { [fan]: root.safe(points) });
        root.change({ curves: all });
        root.holdCurves();
    }

    property bool holding: false

    function holdCurves(): void {
        if (stay.running && (root.holding || Object.keys(root.curves).length > 0)) {
            root.holding = true;
            stay.write(JSON.stringify(root.curves) + "\n");
        }
    }

    // A page shows the speeds: read them while it is open
    property int watchers: 0

    function watch(on: bool): void {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on)
            root.refresh();
    }

    // --- This computer

    function refresh(): void {
        helper.call(["status"], said => {
            if (!said.ok) {
                root.error = said.error;
                return;
            }
            root.machine = said.machine;
            root.drivers = said.drivers;
            root.keys = said.keys;
            root.keyboards = said.keyboards;
            root.fans = said.fans;
            root.catalogue = said.effects;
            root.board = said.board;
            root.lights = said.lights;
            root.trim();
            root.ready = true;
            if (root.watchers > 0)
                root.readCurves();
            if (!root.started) {
                root.started = true;
                root.restore();
            }
        }, null);
    }

    function ask(args: var): void {
        root.answer = null;
        people.call([...args, "--json"], said => {
            root.answer = said.text !== undefined ? said : { ok: false, text: said.error, path: "" };
            root.refresh();
        }, null);
    }

    function addDevice(): void {
        root.ask(["new"]);
    }

    function checkDevice(): void {
        root.ask(["check"]);
    }

    function shareDevice(): void {
        root.ask(["share"]);
    }

    // The system hides the model, and the user knows it
    function useModel(id: string): void {
        root.ask(["use", id]);
    }

    function openFile(path: string): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, path]);
    }

    function tell(title: string, text: string, icon: string): void {
        Quickshell.execDetached(["notify-send", "-e", "-u", "low", "-t", "1800", "-a", root.tr("Devices"), "-i", icon, "-h", "string:x-canonical-private-synchronous:muda-hardware", "--", title, text.replace(/&/g, "&amp;").replace(/</g, "&lt;")]);
    }

    readonly property string engine: `${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/devices/devices.py`

    HelperProcess {
        id: helper

        script: `file://${root.engine}`
    }

    HelperProcess {
        id: people

        script: `file://${root.engine}`
    }

    Process {
        id: glow

        command: ["python3", root.engine, "glow"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.glowSaid(line)
        }
        onStarted: root.toGlow(root.glowState)
    }

    Timer {
        id: linger

        interval: 3000
        onTriggered: glow.running = false
    }

    // Holds the curves and hears what the kernel changes by itself. It sleeps; when the shell ends the fans are automatic again
    Process {
        id: stay

        running: root.ready && (Object.keys(root.curves).length > 0 || (root.machine.kind === "laptop" && (root.fans.own || root.lights.some(l => l.kind === "keyboard"))))
        command: ["python3", root.engine, "stay"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let said;
                try {
                    said = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (said.what === undefined) {
                    root.holding = false;
                    root.holdCurves();
                } else if (said.what === "curves") {
                    root.error = said.ok ? "" : said.error;
                } else if (said.what === "mode") {
                    const mode = ({ "low-power": "quiet", cool: "quiet", quiet: "quiet", balanced: "balanced", "balanced-performance": "performance", performance: "performance" })[said.value];
                    if (!mode || mode === root.fans.mode)
                        return;
                    root.fans = Object.assign({}, root.fans, { mode });
                    if (root.fans.own)
                        root.sayMode(mode);
                } else if (said.what === "light") {
                    root.keyPressed(Number(said.value));
                }
            }
        }
    }

    // The kernel has changed the light itself: only remember it
    function keyPressed(step: int): void {
        const light = root.keyLight();
        if (!light || isNaN(step))
            return;
        const level = Math.round(step * 100 / light.steps);
        root.lights = root.lights.map(l => l.id === light.id ? Object.assign({}, l, { now: step }) : l);
        if (root.looks[light.id])
            root.keepLooks(Object.assign({}, root.looks, { [light.id]: Object.assign(root.look(light.id), step > 0 ? { on: true, level } : { on: false }) }));
        root.sayLight(level);
    }

    // The compositor tells it, nothing is counted here
    IdleMonitor {
        id: idle

        enabled: root.darkAfter > 0 && root.lights.length > 0
        timeout: Math.max(1, root.darkAfter * 60)
        respectInhibitors: false
    }

    Timer {
        id: soon

        interval: 200
        onTriggered: root.showNow(false)
    }

    Timer {
        interval: 2500
        repeat: true
        running: root.watchers > 0 && root.fans.fans.length + root.fans.temps.length > 0
        onTriggered: helper.call(["fans"], said => {
            if (said.ok)
                root.fans = Object.assign({}, root.fans, { fans: said.fans, temps: said.temps });
        }, null)
    }

    // Keys: hyprctl dispatch event muda-shell>>event>>hardware.fansNext
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            const name = event.name === "custom" ? /^muda-shell>>event>>hardware\.(\w+)$/.exec(event.data)?.[1] : "";
            if (!name)
                return;
            // Two steps: Qt 6.12 crashes on a call straight on the literal
            const step = ({
                    fansNext: () => root.stepFanMode(1),
                    fansPrev: () => root.stepFanMode(-1),
                    lightUp: () => root.stepLight(1),
                    lightDown: () => root.stepLight(-1),
                    lightToggle: () => root.toggleLight(),
                    lightOff: () => {
                        if (root.keyLight() && root.look(root.keyLight().id).on)
                            root.toggleLight();
                    },
                    lightProfileNext: () => root.nextProfile(),
                    jobDone: () => root.jobEnded(true),
                    jobFailed: () => root.jobEnded(false),
                    lightEffectNext: () => root.stepEffect(1),
                    lightEffectPrev: () => root.stepEffect(-1)
                })[name];
            if (step)
                step();
        }
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/lights.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text());
                if (kept && typeof kept === "object" && !Array.isArray(kept))
                    root.stored = kept;
            } catch (e) {
                console.warn(`lights.json cannot be read: ${e}`);
            }
            root.refresh();
        }
        onLoadFailed: root.refresh()
    }
}
