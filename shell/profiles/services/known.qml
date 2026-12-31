// SPDX-License-Identifier: GPL-3.0-or-later
// Known screens, places and devices: what goes with them is set again when they are back.
// Resolution, scale, place, main screen and lid are in displays.qml; this has the rest: brightness,
// wallpaper, taskbar and night light of a screen, extended or duplicated, sound, places, mice.
// Every event ends in look(): see what is there now (known.py), then apply(). Kept in STATE/muda/known.json.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.services
import "known.js" as Tables
import qs.utils

Scope {
    id: root

    // The other services, from Services.qml
    required property var displays
    required property var system
    required property var taskbar
    required property var brightness
    required property var wallpaper
    required property var power
    required property var battery
    required property var printers
    required property var inputs
    // PipeWire nodes of the outputs, and the one in use
    property var sinks: []
    property var sink: null
    readonly property bool locked: SessionManager.locked

    signal chooseSink(node: var)

    // { version, screens: { key: { name, kind, brightness, wallpaper, bar, night, mode, sound } },
    //   sets: { setKey: { mode } }, sound: { device: { title, use, volume } },
    //   places: [{ id, name, kind, screens, network, dock, set: { what: value } }],
    //   input: { device: { title, speed, natural, layout } }, padOff }
    readonly property alias kept: store.stored
    property bool started: false
    // While things are set here, a change is not the user's
    property bool busy: true

    // What known.py saw
    property var seen: []
    property string network: ""
    property var docks: []

    readonly property var list: root.displays.list
    property var here: [] // keys of the screens that are together
    readonly property var outer: root.here.filter(k => root.kept.screens?.[k]?.kind !== "panel")
    property string setKey: ""

    // --- Look, then set everything ---------------------------------------------------------------

    function look(): void {
        soon.restart();
    }

    // What changes in the next moments is our own work
    function hold(): void {
        root.busy = true;
        unbusy.restart();
    }

    function apply(): void {
        root.hold();
        // Duplicated or off, Hyprland does not list a screen: the set stays the one from before
        if (root.displays.free && root.list.length > 0) {
            root.here = root.list.map(s => s.key);
            root.setKey = root.here.slice().sort().join(" + ");
            const first = root.kept.screens === undefined;
            for (const s of root.list) {
                root.unhide(s.key);
                const old = root.kept.screens?.[s.key];
                if (old)
                    root.restoreScreen(s, old);
                else
                    root.meet(s, first);
            }
            const mode = root.kept.sets?.[root.setKey]?.mode ?? (root.outer.length === 1 ? root.kept.screens[root.outer[0]].mode : undefined);
            if (mode && !root.question && mode !== root.system.displayMode)
                root.system.setDisplayMode(mode);
        }
        root.applySound();
        root.applyPlace();
        root.applyInput();
    }

    function change(part: string, key: string, values: var): void {
        const all = Object.assign({}, root.kept[part]);
        all[key] = Object.assign({}, all[key], values);
        root.keep({ [part]: all });
    }

    function drop(part: string, key: string): void {
        root.keep({ [part]: Tables.without(root.kept[part], key) });
    }

    function keep(values: var): void {
        store.change(values);
    }

    function infoOf(connector: string): var {
        return root.seen.find(s => s.connector === connector) ?? null;
    }

    function kindOf(connector: string): string {
        return /^(eDP|LVDS|DSI)/.test(connector) ? "panel" : root.infoOf(connector)?.kind ?? "monitor";
    }

    // --- Screens ---------------------------------------------------------------------------------

    // { key, name, connector, kind }: a screen that was never here, waiting for an answer
    property var question: null

    function meet(s: var, quiet: bool): void {
        const kind = root.kindOf(s.name);
        const known = quiet || Boolean(root.displays.has(s.key));
        root.change("screens", s.key, { name: s.model || s.name, kind });
        if (known)
            return;
        // The picture that is on this connector belongs to the screen before
        if (root.wallpaper.hasScreenOverride(s.name))
            root.wallpaper.clearScreen(s.name, true);
        if (kind === "panel")
            return;
        const others = root.list.filter(o => o.name !== s.name);
        // The main one stays the main one
        const main = others.find(o => o.key === root.lastMain) ?? others[0];
        if (main && root.displays.main !== main.name)
            root.displays.setMain(main.name);
        const ask = others.length > 0 && root.system.displays.length > 1;
        const best = { [s.name]: root.bestFor(s, main, ask) };
        if (ask) {
            root.displays.change(best, main?.name ?? s.name);
            root.question = { key: s.key, name: s.model || s.name, connector: s.name, kind };
        } else {
            root.displays.adopt(best, main?.name ?? s.name);
        }
    }

    // Native size, a scale after its real size, to the right of the main one. The highest rate only
    // while somebody is asked: without an answer displays.qml goes back
    function bestFor(s: var, main: var, fast: bool): var {
        const info = root.infoOf(s.name);
        const native = s.modes.filter(m => m.width === info?.width && m.height === info?.height);
        const size = native.length > 0 ? native : s.modes.filter(m => m.width === s.width && m.height === s.height);
        const usual = size.find(m => Math.abs(m.rate - s.rate) < 0.5) ?? size.find(m => Math.abs(m.rate - 60) < 1) ?? size[0];
        const mode = fast ? size.slice().sort((a, b) => b.rate - a.rate)[0] : usual;
        const next = Object.assign({}, s, mode);
        const dpi = info?.mm[0] > 0 ? next.width / (info.mm[0] / 25.4) : 0;
        // A TV is looked at from the sofa; Windows takes 300 % for 4K
        const wanted = root.kindOf(s.name) === "tv" ? (next.width >= 3840 ? 2.5 : 1.5) : dpi > 0 ? Math.max(1, Math.round(dpi / 110 * 4) / 4) : next.width >= 3840 ? 1.5 : 1;
        const scale = root.displays.scalesFor(next).sort((a, b) => Math.abs(a - wanted) - Math.abs(b - wanted))[0] ?? 1;
        const part = { width: next.width, height: next.height, rate: next.rate, scale };
        if (main) {
            // Another one stands there already: to the right of all
            const right = o => o.x + root.displays.size(o).w;
            const others = root.list.filter(o => o.name !== s.name);
            const taken = others.some(o => o !== main && o.x >= right(main));
            Object.assign(part, { x: taken ? Math.max(...others.map(right)) : right(main), y: main.y });
        }
        return part;
    }

    // mode: "extend", "duplicate" or "second" (only the new one)
    function answer(mode: string, always: bool): void {
        const q = root.question;
        if (!q)
            return;
        root.hold();
        const s = root.list.find(s => s.name === q.connector);
        if (root.displays.asking) {
            root.displays.keep();
        } else if (s) {
            // Too late: it went back to the careful mode, which is kept
            const main = root.list.find(o => o.name === root.displays.main && o !== s);
            root.displays.adopt({ [s.name]: root.bestFor(s, main, false) }, root.displays.main);
        }
        if (always) {
            root.change("screens", q.key, { mode });
            root.change("sets", root.setKey, { mode });
        }
        // Sound goes to a TV
        const out = q.kind === "tv" ? root.soundOf(q.name) : null;
        if (out) {
            root.change("screens", q.key, { sound: String(out.name) });
            root.useSink(out);
        }
        root.question = null;
        if (mode !== "extend") {
            later.mode = mode;
            later.restart();
        }
    }

    function dismiss(): void {
        root.answer("extend", false);
    }

    // What is kept for a screen. now: undefined while it cannot be told; usual: not worth keeping by itself
    readonly property var screenParts: [
        {
            key: "brightness", type: "number",
            now: s => root.brightness.canSet(s.name) ? Math.round(root.brightness.levelFor(s.name) * 100) / 100 : undefined,
            put: (s, value) => {
                if (Math.abs(root.brightness.levelFor(s.name) - value) > 0.02)
                    root.brightness.setLevel(s.name, value);
            },
            fact: value => Tr.tr("Brightness %1%").arg(Math.round(value * 100))
        },
        {
            key: "wallpaper", type: "string", usual: "",
            now: s => !root.wallpaper.active ? undefined : root.wallpaper.hasScreenOverride(s.name) ? root.wallpaper.forScreen(s.name) : "",
            put: (s, value) => value === "" ? root.wallpaper.clearScreen(s.name, true) : root.wallpaper.setWallpaper(value, s.name, true),
            fact: value => value !== "" ? Tr.tr("Its own wallpaper") : ""
        },
        {
            key: "bar", type: "boolean", usual: true,
            now: s => !root.taskbar.get("hiddenScreens").includes(s.name),
            put: (s, value) => {
                const others = root.taskbar.get("hiddenScreens").filter(n => n !== s.name);
                root.taskbar.set("hiddenScreens", value ? others : [...others, s.name]);
            },
            fact: value => value ? "" : Tr.tr("No taskbar")
        },
        {
            key: "night", type: "boolean", usual: false,
            now: () => root.system.hasNightLight ? root.system.nightLight : undefined,
            // One night light for all: the main screen decides
            put: (s, value) => {
                if (s.name === root.displays.main)
                    root.system.setNightLight(value);
            },
            fact: value => value ? Tr.tr("Night light") : ""
        }
    ]

    function restoreScreen(s: var, old: var): void {
        for (const part of root.screenParts) {
            const value = old[part.key], now = part.now(s);
            if (typeof value === part.type && now !== undefined && now !== value)
                part.put(s, value);
        }
        const out = old.sound ? root.sinks.find(n => n.name === old.sound) : null;
        if (out && !root.wasHere.includes(s.key))
            root.useSink(out);
    }

    function forgetScreen(key: string): void {
        const rest = data => ({ screens: Tables.without(data.screens, key), sets: Tables.setsWithout(data.sets, key) });
        root.keep(rest(root.kept));
        root.displays.write(Object.assign({}, root.displays.stored, rest(root.displays.stored)));
    }

    function renameScreen(key: string, title: string): void {
        root.change("screens", key, { title: title.trim() });
    }

    // For the page: [{ key, name, kind, here, facts: [text] }], those that are here first
    readonly property var screens: Object.entries(root.kept.screens ?? {}).map(([key, s]) => {
        const mode = root.displays.stored.screens?.[key];
        const facts = [];
        if (mode)
            facts.push(`${mode.width} × ${mode.height}`, Tr.tr("%1 Hz").arg(Math.round(mode.rate)), `${Math.round(mode.scale * 100)}%`);
        for (const part of root.screenParts) {
            if (typeof s[part.key] === part.type)
                facts.push(part.fact(s[part.key]));
        }
        if (s.mode)
            facts.push(({ extend: Tr.tr("Extend"), duplicate: Tr.tr("Duplicate"), first: Tr.tr("PC screen only"), second: Tr.tr("Second screen only") })[s.mode] ?? "");
        return { key, name: s.title || s.name || key, kind: s.kind ?? "monitor", mode: s.mode ?? "", here: root.here.includes(key), facts: facts.filter(Boolean) };
    }).sort((a, b) => Number(b.here) - Number(a.here) || a.name.localeCompare(b.name))

    function setMode(key: string, mode: string): void {
        root.change("screens", key, { mode });
        // Chosen again for the screen: what single sets had goes
        root.keep({ sets: Tables.setsWithout(root.kept.sets, key) });
        if (root.here.includes(key))
            root.look();
    }

    // --- What the user changes is kept -------------------------------------------------------------

    property string lastMain: ""
    property var wasHere: []

    function learn(what: string, screens: var): void {
        if (root.busy)
            return;
        const part = root.screenParts.find(p => p.key === what);
        for (const s of screens) {
            const old = root.kept.screens?.[s.key];
            const now = part.now(s);
            if (old && now !== undefined && old[what] !== now && (what in old || now !== part.usual))
                root.change("screens", s.key, { [what]: now });
        }
    }

    function learnAll(what: string): void {
        if (root.displays.free)
            root.learn(what, root.list);
    }

    Connections {
        target: root.wallpaper

        function onScreenWallpapersChanged(): void {
            root.learnAll("wallpaper");
        }
    }

    Connections {
        target: root.taskbar

        function onChanged(): void {
            root.learnAll("bar");
        }
    }

    Connections {
        target: root.brightness

        function onLevelChanged(screenName: string): void {
            root.learn("brightness", root.list.filter(s => s.name === screenName));
        }
    }

    Connections {
        target: root.system

        function onNightLightChanged(): void {
            root.learnAll("night");
        }
    }

    Connections {
        target: root.displays

        function onModeKept(screens: string, mode: string): void {
            if (screens !== "")
                root.change("sets", screens, { mode });
        }
    }

    // --- Sound -------------------------------------------------------------------------------------

    // Outputs as they were used, the last one first
    property var sinkOrder: []
    property var sinkNames: []
    property var arrived: []
    readonly property string sinkKey: root.sink ? root.soundKey(root.sink) : ""
    readonly property real sinkVolume: root.sink?.audio?.volume ?? -1

    // Every screen on an HDMI connector has the same output: then the screen belongs to the name
    function soundKey(node: var): string {
        const name = String(node?.name ?? "");
        return /hdmi|displayport/i.test(name) && root.outer.length === 1 ? `${name} @ ${root.outer[0]}` : name;
    }

    function soundOf(model: string): var {
        const digital = root.sinks.filter(n => /hdmi|displayport/i.test(String(n.name)));
        return digital.find(n => model !== "" && String(n.description).includes(model) || String(n.nickname ?? "") === model) ?? (digital.length === 1 ? digital[0] : null);
    }

    function useSink(node: var): void {
        if (node && node !== root.sink)
            root.chooseSink(node);
    }

    // [{ id, title, use, volume, here, now }]
    readonly property var sounds: {
        const out = Object.entries(root.kept.sound ?? {}).map(([id, s]) => ({ id, title: s.title || id, use: Boolean(s.use), volume: s.volume ?? -1, here: false, now: false }));
        for (const n of root.sinks) {
            const id = root.soundKey(n);
            let entry = out.find(s => s.id === id);
            if (!entry)
                out.push(entry = { id, title: String(n.description || n.name), use: false, volume: -1 });
            Object.assign(entry, { here: true, now: n === root.sink });
        }
        return out.sort((a, b) => Number(b.here) - Number(a.here) || a.title.localeCompare(b.title));
    }

    function setUse(id: string, on: bool): void {
        const s = root.sounds.find(s => s.id === id);
        root.change("sound", id, { title: s?.title ?? id, use: on });
    }

    function forgetSound(id: string): void {
        root.drop("sound", id);
    }

    function applySound(): void {
        const names = root.sinks.map(n => String(n.name));
        const fresh = names.filter(n => !root.sinkNames.includes(n));
        const gone = root.sinkNames.filter(n => !names.includes(n));
        const first = root.sinkNames.length === 0;
        root.sinkNames = names;
        if (names.length === 0)
            return;
        root.arrived = [...root.arrived, ...fresh].filter((n, i, all) => names.includes(n) && all.indexOf(n) === i);
        const wanted = root.sinks.find(n => fresh.includes(String(n.name)) && root.kept.sound?.[root.soundKey(n)]?.use);
        if (wanted && !first) {
            root.useSink(wanted);
        } else if (gone.includes(root.sinkOrder[0])) {
            // Back to the one before
            const back = root.sinkOrder.find(n => names.includes(n));
            root.useSink(root.sinks.find(n => n.name === back) ?? null);
        }
        root.sinkOrder = root.sinkOrder.filter(n => names.includes(n));
        root.quieter();
    }

    // Just plugged in: never louder than it was
    function quieter(): void {
        const name = String(root.sink?.name ?? "");
        if (!root.arrived.includes(name) || !root.sink?.ready || !root.sink.audio)
            return;
        const old = root.kept.sound?.[root.sinkKey]?.volume;
        if (typeof old === "number" && root.sink.audio.volume > old + 0.005)
            root.sink.audio.volume = old;
        settledSound.restart();
    }

    onSinksChanged: {
        if (root.started && root.sinks.map(n => n.name).join() !== root.sinkNames.join())
            root.look();
    }
    onSinkKeyChanged: {
        const name = String(root.sink?.name ?? "");
        if (name === "")
            return;
        // The one that is gone stays first until applySound() has seen it
        const lost = root.sinkOrder.length > 0 && !root.sinks.some(n => n.name === root.sinkOrder[0]);
        if (!lost)
            root.sinkOrder = [name, ...root.sinkOrder.filter(n => n !== name)];
        root.quieter();
        root.learnPlace();
    }
    onSinkVolumeChanged: {
        if (root.sinkVolume < 0 || root.sinkKey === "" || !root.started)
            return;
        if (root.arrived.includes(String(root.sink.name)))
            root.quieter();
        else
            volumes.restart();
    }

    Timer {
        id: settledSound

        interval: 1500
        onTriggered: root.arrived = root.arrived.filter(n => n !== root.sink?.name)
    }

    // A slider sends many values
    Timer {
        id: volumes

        interval: 600
        onTriggered: root.change("sound", root.sinkKey, { title: String(root.sink?.description || root.sink?.name || ""), volume: Math.round(root.sinkVolume * 100) / 100 })
    }

    // --- Places ------------------------------------------------------------------------------------

    property string placeId: ""
    readonly property var places: root.kept.places ?? []
    readonly property var place: root.places.find(p => p.id === root.placeId) ?? null

    // What a place can set. now: undefined while it cannot be told; text: the value in words
    readonly property var parts: [
        {
            key: "main", title: Tr.tr("Main display"),
            now: () => root.list.find(s => s.name === root.displays.main)?.key,
            text: value => root.screens.find(s => s.key === value)?.name ?? "",
            put: value => root.displays.setMain(root.list.find(s => s.key === value)?.name ?? "")
        },
        {
            key: "sound", title: Tr.tr("Sound output"),
            now: () => root.sink?.name,
            text: value => String(root.sinks.find(n => n.name === value)?.description ?? root.kept.sound?.[value]?.title ?? value),
            put: value => root.useSink(root.sinks.find(n => n.name === value) ?? null)
        },
        {
            key: "wallpaper", title: Tr.tr("Wallpaper"),
            now: () => root.wallpaper.current,
            text: value => value.split("/").pop(),
            put: value => root.wallpaper.setWallpaper(value, "", true)
        },
        {
            key: "power", title: Tr.tr("Power mode"),
            now: () => root.power.hasProfiles ? root.power.profile : undefined,
            text: value => ({ "power-saver": Tr.tr("Best power efficiency"), balanced: Tr.tr("Balanced"), performance: Tr.tr("Best performance") })[value] ?? "",
            put: value => root.power.setProfile(value)
        },
        {
            key: "charge", number: true, title: Tr.tr("Charge limit"),
            now: () => root.battery.available ? root.battery.limit : undefined,
            text: value => value === 100 ? Tr.tr("Off") : `${value}%`,
            put: value => {
                if (root.battery.available)
                    root.battery.setLimit(value);
            }
        },
        {
            key: "saver", number: true, title: Tr.tr("Energy saver"),
            now: () => root.power.hasBattery ? root.power.saverBelow : undefined,
            text: value => value === 0 ? Tr.tr("Never") : Tr.tr("Below %1%").arg(value),
            put: value => root.power.setSaverBelow(value)
        },
        {
            key: "printer", title: Tr.tr("Default printer"),
            now: () => root.printers.printers.find(p => p.default)?.name,
            text: value => value,
            put: value => root.printers.setDefault(value)
        },
        {
            key: "bar", title: Tr.tr("Taskbar"),
            now: () => JSON.stringify(root.taskbar.stored),
            text: () => Tr.tr("As it is there"),
            put: value => {
                try {
                    root.taskbar.restore(JSON.parse(value));
                    root.taskbar.changed();
                } catch (e) {
                    console.warn(`known.json: the taskbar of a place cannot be read: ${e}`);
                }
            }
        }
    ]

    // { key: value } of all that can be told
    readonly property var now: Tables.gather(root.parts.map(p => [p.key, p.now()]).filter(([, value]) => value !== undefined && value !== ""))

    // Those that make sense on this computer
    readonly property var placeParts: root.parts.filter(p => p.key in root.now || root.places.some(q => p.key in (q.set ?? {})))

    // A file from another computer can hold anything
    function fits(part: var, value: var): bool {
        return part.number ? Number.isInteger(value) : typeof value === "string" && value !== "";
    }

    function valueText(key: string, value: var): string {
        const part = root.parts.find(p => p.key === key);
        return root.fits(part, value) ? part.text(value) : "";
    }

    // Several marks: the place with most of them. A laptop alone says nothing about where it is
    function findPlace(): var {
        const points = p => (root.outer.length > 0 && p.screens?.length > 0 && Tables.sameKeys(p.screens, root.here) ? 4 : 0)
            + (p.dock && root.docks.includes(p.dock) ? 2 : 0) + (p.network && p.network === root.network ? 1 : 0);
        return root.places.map(p => ({ p, n: points(p) })).filter(e => e.n > 0).sort((a, b) => b.n - a.n)[0]?.p ?? null;
    }

    function applyPlace(): void {
        const p = root.findPlace();
        const id = p?.id ?? "";
        if (id === root.placeId)
            return;
        root.placeId = id;
        for (const part of root.parts) {
            const value = p?.set?.[part.key];
            if (root.fits(part, value) && value !== root.now[part.key])
                part.put(value);
        }
    }

    // At a place, what is switched on for it follows what the user does there
    function learnPlace(): void {
        if (!root.busy && root.place && root.started)
            learning.restart();
    }

    onNowChanged: root.learnPlace()

    Timer {
        id: learning

        interval: 1500
        onTriggered: {
            if (root.busy || !root.place)
                return;
            const set = Tables.gather(Object.entries(root.place.set).map(([key, value]) => [key, root.now[key] ?? value]));
            if (JSON.stringify(set) !== JSON.stringify(root.place.set))
                root.changePlace(root.placeId, { set });
        }
    }

    function changePlace(id: string, values: var): void {
        root.keep({ places: root.places.map(p => p.id === id ? Object.assign({}, p, values) : p) });
    }

    // What this place is known by
    readonly property var marksHere: ({ screens: root.outer.length > 0 ? root.here : [], network: root.network, dock: root.docks[0] ?? "" })
    readonly property bool canAddPlace: root.place === null && (root.network !== "" || root.docks.length > 0 || root.outer.length > 0)

    // kind: "home", "school", "work" or "other"
    function addPlace(name: string, kind: string): void {
        const id = Date.now().toString(36);
        root.keep({ places: [...root.places, Object.assign({ id, name: name.trim(), kind, set: {} }, root.marksHere)] });
        root.placeId = id;
    }

    // Another router, another screen
    function hereIs(id: string): void {
        root.changePlace(id, root.marksHere);
        root.look();
    }

    function forgetPlace(id: string): void {
        root.keep({ places: root.places.filter(p => p.id !== id) });
        if (id === root.placeId)
            root.placeId = "";
    }

    function setPart(id: string, key: string, on: bool): void {
        const p = root.places.find(p => p.id === id);
        if (!p)
            return;
        const set = Tables.without(p.set, key);
        if (on)
            set[key] = root.now[key] ?? "";
        root.changePlace(id, { set });
    }

    function marks(p: var): string {
        return [p.screens?.length > 0 ? p.screens.map(k => root.screens.find(s => s.key === k)?.name ?? Tr.tr("Display")).join(" + ") : "", p.dock ? Tr.tr("Dock") : "", p.network ? Tr.tr("Network") : ""].filter(Boolean).join(", ");
    }

    // --- Mice and keyboards --------------------------------------------------------------------------

    // [{ name, title, kind: "mouse", "touchpad" or "keyboard" }]
    property var devices: []
    readonly property bool padOff: root.kept.padOff === true

    function applyInput(): void {
        if (root.padOff || Object.keys(root.kept.input ?? {}).length > 0)
            root.readDevices();
    }

    function readDevices(): void {
        deviceReader.running = true;
    }

    function inputOf(name: string): var {
        return root.kept.input?.[name] ?? {};
    }

    // values: { speed: -1 to 1, natural, layout }
    function setInput(name: string, values: var): void {
        root.change("input", name, values);
        root.sendInput();
    }

    function forgetInput(name: string): void {
        root.drop("input", name);
        // Hyprland gives a device its usual values only when it reads its configuration
        Quickshell.execDetached(["hyprctl", "reload"]);
    }

    function setPadOff(on: bool): void {
        root.keep({ padOff: on });
        root.readDevices();
        if (!on)
            root.sendInput();
    }

    function sendInput(): void {
        const mouse = root.devices.some(d => d.kind === "mouse");
        const pads = root.devices.filter(d => d.kind === "touchpad").map(d => d.name);
        const padOn = "padOff" in root.kept ? root.inputs.values.touchpad !== false && !(root.padOff && mouse) : undefined;
        const lines = [...new Set([...Object.keys(root.kept.input ?? {}), ...pads])]
            .map(name => Tables.deviceLine(name, root.inputOf(name), pads.includes(name) ? padOn : undefined)).filter(Boolean);
        if (lines.length > 0)
            Quickshell.execDetached(["hyprctl", "eval", lines.join(" ")]);
    }

    Process {
        id: deviceReader

        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.devices = Tables.devicesOf(JSON.parse(text));
                    root.sendInput();
                } catch (e) {}
            }
        }
    }

    // --- A file for another computer -----------------------------------------------------------------

    property var files: []
    property string message: ""
    property bool failed: false

    function findFiles(): void {
        helper.call(["files"], said => root.files = said.files ?? [], null);
    }

    function exportFile(hide: bool): void {
        if (helper.running === "export")
            return;
        helper.call(["export", hide ? "1" : "0"], said => {
            root.say(said, Tr.tr("Saved as %1").arg(said.path));
            root.findFiles();
        }, null, JSON.stringify({ displays: root.displays.stored, known: root.kept }));
    }

    function say(said: var, done: string): void {
        root.failed = !said.ok;
        root.message = said.ok ? done : said.error;
    }

    // What is here already wins; the file adds the rest
    function importFile(path: string): void {
        helper.call(["import", path], said => {
            root.say(said, Tr.tr("The known screens and places were added."));
            if (!said.ok)
                return;
            const both = (a, b) => Object.assign({}, a, b);
            const mine = root.displays.stored;
            root.displays.write(Object.assign({}, mine, { screens: both(said.displays.screens, mine.screens), sets: both(said.displays.sets, mine.sets) }));
            const next = { places: [...root.places, ...said.known.places.filter(p => !root.places.some(q => q.id === p.id))] };
            for (const part of ["screens", "sets", "sound", "input"])
                next[part] = both(said.known[part], root.kept[part]);
            root.keep(next);
            root.look();
        }, null);
    }

    // A file without serials has the MD5 of a key: give it its name when the screen is here
    function unhide(key: string): void {
        const mark = `md5:${Qt.md5(key)}`;
        const mine = Tables.named(root.kept, mark, key);
        if (mine)
            root.keep(mine);
        const modes = Tables.named(root.displays.stored, mark, key);
        if (modes) {
            root.displays.write(modes);
            root.displays.restore();
        }
    }

    // --- Events --------------------------------------------------------------------------------------

    HelperProcess {
        id: helper

        script: "known.py"
    }

    // A dock brings many devices and routes, and nobody says which is the last
    Timer {
        id: soon

        interval: 900
        onTriggered: root.see()
    }

    function see(): void {
        if (!store.settled)
            return root.look();
        soon.stop();
        helper.call(["look"], said => {
            if (said.ok) {
                root.seen = said.screens;
                root.network = said.network;
                root.docks = said.docks;
                const sums = Tables.gather(said.screens.filter(s => s.weak).map(s => [s.connector, s.sum]));
                if (JSON.stringify(sums) !== JSON.stringify(root.displays.sums))
                    root.displays.sums = sums;
            }
            root.started = true;
            root.apply();
        }, null);
    }

    Timer {
        id: unbusy

        interval: 2500
        onTriggered: {
            root.busy = false;
            root.wasHere = root.here;
            root.lastMain = root.now.main ?? "";
        }
    }

    Timer {
        id: later

        property string mode: ""

        interval: 1800
        onTriggered: root.system.setDisplayMode(later.mode)
    }

    onListChanged: {
        // The screen that was asked about is gone
        if (root.question && root.displays.free && !root.list.some(s => s.name === root.question.connector))
            root.question = null;
    }
    onLockedChanged: {
        if (!root.locked)
            root.look();
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (["monitoradded", "monitorremoved", "configreloaded"].includes(event.name))
                root.hold();
        }
    }

    Connections {
        target: Hypr

        function onScreensPlaced(): void {
            root.see();
        }
    }

    component Listener: Process {
        id: listener

        required property var program
        required property var means

        signal heard

        command: ["setpriv", "--pdeathsig", "TERM", ...listener.program]
        stdout: SplitParser {
            onRead: line => {
                if (listener.means.test(line))
                    listener.heard();
            }
        }
    }

    // Docks, mice and routers say it themselves. Only when something depends on them
    Listener {
        running: root.started && (root.padOff || root.places.some(p => p.dock))
        program: ["udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device", "--subsystem-match=thunderbolt", "--subsystem-match=input"]
        means: / (add|remove) /
        onHeard: root.look()
    }

    Listener {
        running: root.started && root.places.some(p => p.network)
        program: ["ip", "monitor", "route"]
        means: /default/
        onHeard: root.look()
    }

    Kept {
        id: store

        name: "known"
    }
}
