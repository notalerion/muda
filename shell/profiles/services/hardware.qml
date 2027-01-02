// SPDX-License-Identifier: GPL-3.0-or-later
// What this computer is, its lights and its fans. What a device can and how it is reached: modules/devices (docs/DEVICES.md).
// Nothing is written to a light or a fan before the user has chosen something. The charge limit is in battery.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc
import qs.pieces
import qs.services
import qs.utils
import "hardware.js" as Sums

Scope {
    id: root

    // Given by whoever makes it
    property string style: "default"
    property string accent: ""
    readonly property bool locked: SessionManager.locked
    readonly property bool onBattery: Power.onBattery
    readonly property bool lidClosed: Power.lidAlone
    // Backup power: no light at all
    readonly property bool low: Reserve.on
    property var stylePalette: []
    // 0 to 1, below 0: not known
    readonly property real volume: Audio.muted ? 0 : Math.min(1, Audio.volume)
    readonly property real screenLevel: Brightness.monitors[0]?.brightness ?? -1

    property bool ready: false
    property string error: ""
    // { kind: laptop or desktop, name, maker, family, product, board, battery, models: what the user may say it is }
    property var machine: ({ kind: "desktop", name: "", battery: false, models: [] })
    // [{ id, name, level: model, family, maker or generic, tried, note, source: muda or user, path }], the most exact first
    property var drivers: []
    // [{ id, name, kind, steps, now, hasLevel, scaled, zones: [{ id, name }], effects: [{ id, name, colors, speed, zones }], usable, why }]
    property var lights: []
    // { modes, mode, own: more than the power mode, curves: modes that have one, floor, fans: [{ name, rpm }], temps: [{ name, degrees }] }
    property var fans: ({ modes: [], mode: "", own: false, curves: [], floor: [], fans: [], temps: [] })
    readonly property string fanModes: root.fans.modes.join("\n")
    readonly property var fanChoices: root.fanModes.split("\n").filter(Boolean).map(m => ({ text: root.modeNames[m], value: m }))

    // What the user chose. curves: { mode: { fan: [[degrees, percent]] } }
    readonly property alias stored: file.stored
    readonly property bool together: root.stored.together === true
    readonly property bool perStyle: root.stored.perStyle === true
    readonly property real darkAfter: Number(root.stored.darkAfter) || 0 // minutes, 0: never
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

    readonly property var modeNames: ({ quiet: Tr.tr("Quiet"), balanced: Tr.tr("Balanced"), performance: Tr.tr("Performance") })
    readonly property string modeName: root.modeNames[root.fans.mode] ?? ""
    readonly property var palette: ["#ffffff", "#ff2a00", "#ff8c00", "#ffd000", "#00c853", "#00b4d8", "#1e3cff", "#8a2be2", "#ff3ea5"]

    // Names the kernel gives: "cpu fan", "cpu_fan", "fan1"
    function fanName(name: string): string {
        if (/cpu/i.test(name))
            return Tr.tr("Processor fan");
        if (/gpu/i.test(name))
            return Tr.tr("Graphics fan");
        const number = /^fan ?_?(\d+)$/i.exec(name)?.[1];
        return number ? Tr.tr("Fan %1").arg(number) : name;
    }

    // How well this computer is known, in words
    readonly property string knownText: {
        const best = root.drivers.find(d => d.level !== "generic");
        if (!root.ready)
            return "";
        if (!best)
            return Tr.tr("Not known by name: what the system offers everywhere works");
        if (best.source === "user")
            return Tr.tr("With your own device file");
        const how = best.level === "model" ? Tr.tr("This model is known") : Tr.tr("The maker is known, this model is not");
        return best.tried ? how : `${how}. ${Tr.tr("Not tried on a real one yet")}`;
    }

    // What the user changed and the device has not taken yet: { light id, "mode" or "curves": puts back what was there }
    property var untaken: ({})

    function changing(what: string, back: var): void {
        if (!root.untaken[what])
            root.untaken[what] = back;
    }

    // An older choice was taken while a newer one is on its way: from now on that one is what was there
    function takenBefore(what: string, said: var, back: var): void {
        if (said.ok && root.untaken[what])
            root.untaken[what] = back;
    }

    // Shown at once, and back again when the device says no. What only comes back at a start or after a sleep stays chosen
    function heard(what: string, said: var): void {
        const back = root.untaken[what];
        delete root.untaken[what];
        root.error = said.ok ? "" : said.error;
        if (said.ok || !back)
            return;
        back();
        root.tell(Tr.tr(root.lightOf(what)?.name ?? "Fan mode"), said.error, "dialog-warning");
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

    // With the lights nobody has touched, as they are now
    function allLooks(): var {
        const out = Object.assign({}, root.looks);
        for (const light of root.lights.filter(l => l.usable && !out[l.id]))
            out[light.id] = root.look(light.id);
        return out;
    }

    function keepLooks(looks: var): void {
        if (root.perStyle)
            file.change({ styles: Object.assign({}, root.stored.styles, { [root.style]: looks }) });
        else
            file.change({ looks });
    }

    function wearAgain(id: string, look: var): void {
        const kept = Object.assign({}, root.looks, { [id]: look });
        if (!look)
            delete kept[id];
        root.keepLooks(kept);
    }

    function wear(looks: var, ids: var): void {
        for (const id of ids) {
            const before = root.looks[id];
            root.changing(id, () => root.wearAgain(id, before));
        }
        root.keepLooks(looks);
        root.show(ids);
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
        root.wear(looks, ids);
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
        all.forEach(z => zones[z.id] = Sums.mixed(from, to, all.length > 1 ? z.box[0] / (1 - z.box[2]) : 0));
        root.setLook(id, { zones, effect: "static", accent: false, on: true, color: from, color2: to });
    }

    // key: together, perStyle, darkAfter, darkOnBattery, darkLocked or darkLid
    function setOption(key: string, value: var): void {
        // From now on somebody else switches them: what they show now has to be known
        const before = root.allLooks();
        const part = { [key]: value };
        if (key === "perStyle" && value)
            part.styles = Object.assign({}, root.stored.styles, { [root.style]: root.stored.styles?.[root.style] ?? before });
        else if (!root.perStyle)
            part.looks = before;
        file.change(part);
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

    // What a page of the lights offers, for every style. The first usable one stands for all when they are set together
    readonly property var lightsShown: root.together ? root.lights.filter(l => l.usable).slice(0, 1) : root.lights
    readonly property var speeds: [{ text: Tr.tr("Slow"), value: "low" }, { text: Tr.tr("Medium"), value: "med" }, { text: Tr.tr("Fast"), value: "high" }]
    readonly property var darkTimes: [0, 0.25, 0.5, 1, 2, 5, 10, 30].map(n => ({ text: n === 0 ? Tr.tr("Never") : n < 1 ? Tr.tr("After %1 seconds").arg(n * 60) : n === 1 ? Tr.tr("After 1 minute") : Tr.tr("After %1 minutes").arg(n), value: n }))
    readonly property var reactions: !root.canDraw ? [] : [
        { key: "keys", title: Tr.tr("Typed keys glow"), sub: root.keysWhy || Tr.tr("Only where a key was pressed, never which one; nothing is kept") },
        { key: "heat", title: Tr.tr("Heat of the processor as a bar"), sub: "" },
        { key: "volume", title: Tr.tr("Volume as a bar while it changes"), sub: "" },
        { key: "brightness", title: Tr.tr("Screen brightness as a bar while it changes"), sub: "" },
        { key: "jobs", title: Tr.tr("A colour when a job ends"), sub: Tr.tr("In a terminal: make; muda device job $?") }
    ]

    function presetChoices(id: string): var {
        const effects = root.lightOf(id)?.effects ?? [];
        return root.presets.filter(p => effects.some(e => e.id === p.effect)).map(p => ({ text: p.name, value: p }));
    }

    function effectChoices(id: string): var {
        return (root.lightOf(id)?.effects ?? []).map(e => ({ text: Tr.tr(e.name), value: e.id }));
    }

    function sourceChoices(id: string): var {
        return [{ text: Tr.tr("Own"), value: "own" }, { text: Tr.tr("Accent colour"), value: "accent" }, ...(root.lightOf(id)?.draws ? [{ text: Tr.tr("Colours of the style"), value: "palette" }] : [])];
    }

    function sourceOf(id: string): string {
        const look = root.look(id);
        return look.accent ? "accent" : look.palette ? "palette" : "own";
    }

    // Those with a list to choose from, and those with a range. By the effect, not the light: a value that changes leaves the rows alone
    function listSettings(effect: var): var {
        return (effect?.settings ?? []).filter(s => s.choices.length > 0).map(s => Object.assign({}, s, { name: Tr.tr(s.name), choices: s.choices.map(c => ({ text: Tr.tr(c.name), value: c.value })) }));
    }

    function rangeSettings(effect: var): var {
        return (effect?.settings ?? []).filter(s => s.choices.length === 0).map(s => Object.assign({}, s, { name: Tr.tr(s.name) }));
    }

    // part: 0 to 1, how far along its range
    function settingPart(id: string, setting: var): real {
        return (root.settingOf(id, setting) - setting.min) / (setting.max - setting.min);
    }

    function setSettingPart(id: string, setting: var, part: real): void {
        root.setSetting(id, setting.id, Math.round((setting.min + part * (setting.max - setting.min)) * 100) / 100);
    }

    // part: 0 to 1; the device has only some steps, the lowest is not dark
    function setLevelPart(id: string, part: real): void {
        const steps = Math.min(100, root.lightOf(id)?.steps ?? 100);
        const level = Math.round(Math.max(1, Math.round(part * steps)) * 100 / steps);
        if (level !== root.look(id).level)
            root.setLook(id, { level, on: true });
    }

    // source: own, accent or palette
    function setSource(id: string, source: string): void {
        root.setLook(id, { accent: source === "accent", palette: source === "palette", zones: ({}) });
    }

    function setReact(key: string, value: var): void {
        const light = root.keyLight() ?? root.lights.find(l => l.draws);
        if (value === true && light && root.look(light.id).effect === "")
            root.setLook(light.id, { effect: "static", on: true });
        file.change({ react: Object.assign({}, root.stored.react, { [key]: value }) });
        root.show(Object.keys(root.looks));
    }

    readonly property var presets: [
        { name: Tr.tr("Ocean"), effect: "tide", color: "#00a0ff", color2: "#001030" },
        { name: Tr.tr("Sunset"), effect: "blend", color: "#ff5a00", color2: "#8a2be2" },
        { name: Tr.tr("Northern lights"), effect: "aurora", color: "#00ff9c", color2: "#5a2bff" },
        { name: Tr.tr("Embers"), effect: "ember", color: "#ff5a00", color2: "#a00000" },
        { name: Tr.tr("Night sky"), effect: "stars", color: "#cfe4ff", color2: "#02051a" },
        { name: Tr.tr("Red"), effect: "static", color: "#ff0000", color2: "#000000" },
        { name: Tr.tr("White"), effect: "static", color: "#ffffff", color2: "#000000" }
    ]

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
        const looks = root.allLooks();
        root.keepLooks(looks);
        const entry = { name: called, looks };
        file.change({ profiles: root.profiles.some(p => p.name === called) ? root.profiles.map(p => p.name === called ? entry : p) : [...root.profiles, entry] });
    }

    function useProfile(name: string): void {
        const chosen = root.profiles.find(p => p.name === name);
        if (!chosen)
            return;
        root.wear(chosen.looks, Object.keys(chosen.looks));
    }

    function dropProfile(name: string): void {
        file.change({ profiles: root.profiles.filter(p => p.name !== name) });
    }

    function nextProfile(): void {
        if (root.profiles.length === 0)
            return;
        const next = root.profiles[(root.profiles.findIndex(p => p.name === root.profile) + 1) % root.profiles.length];
        root.useProfile(next.name);
        root.tell(Tr.tr("Light profile"), next.name, "keyboard-brightness");
    }

    readonly property var glowing: root.lights.filter(l => root.look(l.id).effect !== "" && (root.lightWatchers > 0 || root.drawnHere(l.id)))
    readonly property bool glowNeeded: root.started && root.glowing.length > 0
    readonly property string glowState: !root.glowNeeded ? "" : JSON.stringify({
        show: root.lightWatchers > 0,
        react: { keys: root.react.keys && !root.locked, heat: root.react.heat },
        lights: root.glowing.map(l => {
            const look = root.look(l.id);
            const zoneMap = look.accent || look.palette ? {} : (look.zones ?? {});
            return {
                id: l.id,
                drive: root.drawnHere(l.id),
                scale: l.scaled ? look.level / 100 : 1,
                places: l.places ?? [],
                frames: l.frames ?? null,
                look: {
                    effect: look.effect,
                    colors: root.colorsOf(look),
                    zones: zoneMap,
                    zoneList: Object.entries(zoneMap).map(([k, v]) => ({ id: k, color: String(v) })),
                    settings: look.settings[look.effect] ?? {},
                    speed: look.speed
                }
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
        if (glow.running) {
            glow.write(line + "\n");
            return;
        }
        if (line !== root.glowState)
            glow.pending = [...glow.pending, line];
        if (root.glowNeeded || glow.pending.length > 0) {
            linger.stop();
            glow.running = true;
        }
    }

    function bar(level: real): void {
        if (level >= 0)
            root.toGlow(JSON.stringify({ bar: level, color: root.accent || "#ffffff" }));
    }

    onVolumeChanged: {
        if (root.started && root.react.volume)
            root.bar(root.volume);
    }
    onScreenLevelChanged: {
        if (root.started && root.react.brightness)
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
        const said = Json.read(line, null, "hardware glow");
        if (!said)
            return;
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
    // { light id: "all" or "level" }
    property var waiting: ({})
    // Lights the device has been told and has not answered yet
    property int unanswered: 0
    property bool started: false
    property var outByRule: ({})

    // Not at once: a slider that moves would write many times, and some devices keep each one on disk
    function show(ids: var): void {
        for (const id of ids)
            root.waiting[id] = "all";
        soon.restart();
    }

    // A slow device gets the newest when it has answered, not all that was in between
    function showNow(): void {
        if (root.unanswered > 0)
            return;
        const waiting = root.waiting;
        root.waiting = {};
        for (const id of Object.keys(waiting)) {
            const light = root.lightOf(id);
            if (!light?.usable) {
                delete root.untaken[id];
                continue;
            }
            const chosen = root.looks[id];
            const look = root.look(id);
            const sent = Object.assign({}, look, { color: root.shownColor(look) });
            if (look.accent)
                sent.zones = {};
            const drawn = root.drawnHere(id);
            const wasOutByRule = root.outByRule[id] === true;
            const othersSwitchItToo = root.lidClosed || root.low;
            const goesDark = root.dark && !wasOutByRule && waiting[id] === "level" && !othersSwitchItToo;
            root.outByRule[id] = root.dark;
            if (root.dark)
                sent.on = false;
            // Pictures lie over a colour that stands still. It is written once, not with each change
            if (drawn && root.applied[id] === "static" && light.scaled) {
                delete root.untaken[id];
                continue;
            }
            if (drawn)
                sent.effect = root.applied[id] === "static" ? "" : "static";
            // The device remembers its effect: only the light goes on again
            else if (waiting[id] === "level" && !light.scaled)
                sent.effect = "";
            if (drawn)
                sent.zones = {};
            if (sent.effect !== "" && sent.on)
                root.applied[id] = drawn || light.scaled && root.dark ? "static" : sent.effect;
            else if (light.scaled && !sent.on)
                root.applied[id] = "";
            root.unanswered++;
            setter.call(["light", id, JSON.stringify(sent)], said => {
                root.unanswered--;
                if (!said.ok) {
                    delete root.applied[id];
                    root.outByRule[id] = wasOutByRule;
                } else if (goesDark && root.waiting[id] !== "all") {
                    root.keepStep(id, said.was);
                }
                if (root.waiting[id])
                    root.takenBefore(id, said, () => root.wearAgain(id, chosen));
                else
                    root.heard(id, said);
                if (said.unsupported)
                    root.refuse(id, said.unsupported);
                if (drawn)
                    root.toGlow('{"again":true}');
                if (!soon.running)
                    root.showNow();
            }, null);
        }
    }

    // This device does not have the effect although its kind does: it is not offered again
    function refuse(id: string, effect: string): void {
        const all = Object.assign({}, root.stored.unsupported);
        all[id] = [...new Set([...(all[id] ?? []), effect])];
        file.change({ unsupported: all });
        root.trim();
        root.error = Tr.tr("This device does not have that effect.");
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
            root.waiting[id] = root.waiting[id] ?? "level";
        root.showNow();
    }
    onAccentChanged: {
        if (root.started)
            root.show(Object.keys(root.looks).filter(id => root.looks[id].accent));
    }
    onStyleChanged: {
        if (!root.started || !root.perStyle)
            return;
        root.lights.forEach(l => delete root.untaken[l.id]);
        Qt.callLater(root.restore);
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
        root.tell(light.name, Tr.tr(next.name), "keyboard-brightness");
    }

    function sayLight(level: real): void {
        root.tell(Tr.tr("Keyboard light"), level > 0 ? `${Math.round(level)} %` : Tr.tr("Off"), "keyboard-brightness");
    }

    // --- Fans

    property string newestMode: ""

    function setFanMode(mode: string): void {
        if (!root.fans.modes.includes(mode))
            return;
        root.newestMode = mode;
        const before = root.fans.mode;
        const back = to => () => root.fans = Object.assign({}, root.fans, { mode: to });
        root.changing("mode", back(before));
        root.fans = Object.assign({}, root.fans, { mode });
        setter.call(["mode", mode], said => {
            if (mode !== root.newestMode) {
                root.takenBefore("mode", said, back(mode));
                return;
            }
            root.fans = Object.assign({}, root.fans, { mode });
            root.heard("mode", said);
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

    function sayMode(mode: string): void {
        root.tell(Tr.tr("Fan mode"), root.modeNames[mode] ?? mode, "power-profile-" + (mode === "quiet" ? "power-saver" : mode));
    }

    function readCurves(): void {
        if (root.fans.curves.length > 0) {
            helper.call(["curves"], said => {
                if (said.ok)
                    root.deviceCurves = said.fans;
            }, null);
        }
    }

    function safe(points: var): var {
        return Sums.safe(points, root.fans.floor);
    }

    readonly property var coolerCurve: root.safe(Sums.STRONG_CURVE)
    readonly property var fanNames: Object.keys(root.deviceCurves)

    // "automatic", "cooler" or "own"
    function curveKind(mode: string): string {
        const kept = root.curves[mode];
        if (!kept)
            return "automatic";
        return Object.values(kept).every(c => Sums.same(c, root.coolerCurve)) ? "cooler" : "own";
    }

    function curve(mode: string, fan: string): var {
        return root.curves[mode]?.[fan] ?? (mode === root.fans.mode ? root.deviceCurves[fan] : null) ?? Sums.STRONG_CURVE;
    }

    function setCurveKind(mode: string, kind: string): void {
        const all = Object.assign({}, root.curves);
        if (kind === "automatic") {
            delete all[mode];
        } else {
            const names = root.fanNames.length > 0 ? root.fanNames : ["cpu", "gpu"];
            const own = {};
            for (const fan of names)
                own[fan] = root.safe(kind === "cooler" ? Sums.STRONG_CURVE : root.curve(mode, fan));
            // Else it would be called cooler again
            const first = own[names[0]][0];
            if (kind === "own" && Sums.same(own[names[0]], root.coolerCurve))
                first[1] = Math.max(0, first[1] - 5);
            all[mode] = own;
        }
        root.keepCurves(all);
    }

    function setCurve(mode: string, fan: string, points: var): void {
        const all = Object.assign({}, root.curves);
        all[mode] = Object.assign({}, all[mode], { [fan]: root.safe(points) });
        root.keepCurves(all);
    }

    function keepCurves(curves: var): void {
        const before = root.curves;
        root.changing("curves", () => {
            file.change({ curves: before });
            root.holdCurves();
        });
        file.change({ curves });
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
        Paths.openFolder(path);
    }

    function tell(title: string, text: string, icon: string): void {
        notices.tell(title, text, icon, { options: ["-e", "-u", "low", "-t", "1800", "-h", "string:x-canonical-private-synchronous:muda-hardware"] });
    }

    Notices {
        id: notices

        app: Tr.tr("Devices")
    }

    readonly property string engine: `${Paths.modules}/devices/devices.py`
    readonly property string pulse: Paths.pulse

    HelperProcess {
        id: helper

        script: `file://${root.engine}`
    }
    HelperProcess {
        id: fansHelper

        script: "sh"
    }

    HelperProcess {
        id: setter

        script: `file://${root.engine}`
        repeats: true
        limit: 30
    }

    HelperProcess {
        id: people

        script: `file://${root.engine}`
    }

    Process {
        id: glow

        property var pending: []

        command: ["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec setpriv --pdeathsig TERM "$1" glow "$2"; fi; exec setpriv --pdeathsig TERM python3 "$2" glow', "sh", root.pulse, root.engine]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.glowSaid(line)
        }
        onStarted: {
            const queued = glow.pending;
            glow.pending = [];
            if (root.glowState !== "")
                glow.write(root.glowState + "\n");
            queued.forEach(line => glow.write(line + "\n"));
        }
    }

    Timer {
        id: linger

        interval: 3000
        onTriggered: glow.running = false
    }

    Process {
        id: stay

        running: root.ready && (Object.keys(root.curves).length > 0 || (root.machine.kind === "laptop" && (root.fans.own || root.lights.some(l => l.kind === "keyboard"))))
        command: ["sh", "-c", 'if [ "$3" = "0" ] && [ -x "$1" ]; then BLOOD_THREADS=1 exec setpriv --pdeathsig TERM "$1" stay "$2"; fi; exec setpriv --pdeathsig TERM python3 "$2" stay', "sh", root.pulse, root.engine, String(Object.keys(root.curves).length)]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const said = Json.read(line, null, "hardware stay");
                if (!said)
                    return;
                if (said.what === undefined) {
                    root.holding = false;
                    root.holdCurves();
                } else if (said.what === "curves") {
                    root.heard("curves", said);
                } else if (said.what === "mode") {
                    if (said.value === "" || said.value === root.fans.mode || root.untaken.mode)
                        return;
                    root.fans = Object.assign({}, root.fans, { mode: said.value });
                    if (root.fans.own)
                        root.sayMode(said.value);
                } else if (said.what === "light") {
                    root.keyPressed(Number(said.value));
                }
            }
        }
    }

    function keepStep(id: string, step: var): void {
        const light = root.lightOf(id);
        const look = root.look(id);
        if (!light || !root.looks[id] || typeof step !== "number" || step === (look.on ? Math.max(1, Math.round(look.level * light.steps / 100)) : 0))
            return;
        root.keepLooks(Object.assign({}, root.looks, { [id]: Object.assign(look, step > 0 ? { on: true, level: Math.round(step * 100 / light.steps) } : { on: false }) }));
    }

    // The kernel has changed the light itself: only remember it
    function keyPressed(step: int): void {
        const light = root.keyLight();
        if (!light || isNaN(step))
            return;
        const level = Math.round(step * 100 / light.steps);
        root.lights = root.lights.map(l => l.id === light.id ? Object.assign({}, l, { now: step }) : l);
        root.keepStep(light.id, step);
        const olderLevelOnItsWay = root.unanswered > 0;
        if (olderLevelOnItsWay && root.looks[light.id]) {
            root.waiting[light.id] = root.waiting[light.id] ?? "level";
            soon.restart();
        }
        root.sayLight(level);
    }

    // The compositor tells it, nothing is counted here
    IdleClock {
        id: idle

        wanted: root.darkAfter > 0 && root.lights.length > 0
        wait: root.darkAfter * 60
        respectInhibitors: false
    }

    Timer {
        id: soon

        interval: 200
        onTriggered: root.showNow()
    }

    Timer {
        interval: 2500
        repeat: true
        running: root.watchers > 0 && root.fans.fans.length + root.fans.temps.length > 0
        onTriggered: fansHelper.call(["-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" fans; fi; exec python3 "$2" fans', "sh", root.pulse, root.engine], said => {
            if (said.ok)
                root.fans = Object.assign({}, root.fans, { fans: said.fans, temps: said.temps });
        }, null)
    }

    readonly property var acts: ({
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
        })

    // Keys: hyprctl dispatch event muda-shell>>event>>hardware.fansNext
    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            const act = topic === "event" && text.startsWith("hardware.") ? root.acts[text.slice(9)] : null; // two steps: Qt 6.12 crashes on a call straight on the look-up
            if (act)
                act();
        }
    }

    Kept {
        id: file

        name: "lights"
        onSettledChanged: root.refresh()
    }
}
