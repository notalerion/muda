// SPDX-License-Identifier: GPL-3.0-or-later
// Known screens, places and devices: what goes with them is set again when they are back.
// Resolution, scale, place, main screen and lid are in displays.qml; this has the rest: brightness,
// wallpaper, taskbar and night light of a screen, extended or duplicated, sound, places, mice.
// Every event ends in look(): see what is there now (known.py), then apply(). Kept in STATE/muda/known.json.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    // The other services, from Services.qml. A missing one: that part is left alone
    property var displays: null
    property var system: null
    property var taskbar: null
    property var brightness: null
    property var wallpaper: null
    property var power: null
    property var battery: null
    property var printers: null
    property var inputs: null
    // PipeWire nodes of the outputs, and the one in use
    property var sinks: []
    property var sink: null
    property bool locked: false
    property var tr: text => text

    signal chooseSink(node: var)

    // { version, screens: { key: { name, kind, brightness, wallpaper, bar, night, mode, sound } },
    //   sets: { setKey: { mode } }, sound: { device: { title, use, volume } },
    //   places: [{ id, name, kind, screens, network, dock, set: { what: value } }],
    //   input: { device: { title, speed, natural, layout } }, padOff }
    property var kept: ({})
    property bool started: false
    // While things are set here, a change is not the user's
    property bool busy: true

    // What known.py saw
    property var seen: []
    property string network: ""
    property var docks: []

    readonly property var list: root.displays?.list ?? []
    property var here: [] // keys of the screens that are together
    property string setKey: ""

    // --- Look, then set everything ---------------------------------------------------------------

    function look(): void {
        soon.restart();
    }

    function apply(): void {
        root.busy = true;
        unbusy.restart();
        // Duplicated or off, Hyprland does not list a screen: the set stays the one from before
        const free = Boolean(root.displays?.free);
        if (free && root.list.length > 0) {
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
            const outer = root.list.filter(s => root.kindOf(s.name) !== "panel");
            const mode = root.kept.sets?.[root.setKey]?.mode ?? (outer.length === 1 ? root.kept.screens?.[outer[0].key]?.mode : undefined);
            if (mode && !root.question && mode !== root.system?.displayMode)
                root.system?.setDisplayMode(mode);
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

    function keep(values: var): void {
        root.kept = Object.assign({ version: 1 }, root.kept, values);
        Qt.callLater(root.save);
    }

    function save(): void {
        store.setText(JSON.stringify(root.kept, null, 2));
    }

    // [[key, value]] to an object; the engine has no Object.fromEntries
    function gather(pairs: var): var {
        const out = {};
        for (const [key, value] of pairs)
            out[key] = value;
        return out;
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
        const known = quiet || Boolean(root.displays.has?.(s.key));
        root.change("screens", s.key, { name: s.model || s.name, kind });
        if (known)
            return;
        // The picture that is on this connector belongs to the screen before
        if (root.wallpaper?.hasScreenOverride(s.name))
            root.wallpaper.clearScreen(s.name, true);
        if (kind === "panel")
            return;
        const others = root.list.filter(o => o.name !== s.name);
        // The main one stays the main one
        const main = others.find(o => o.key === root.lastMain) ?? others[0];
        if (main && root.displays.main !== main.name)
            root.displays.setMain(main.name);
        const ask = others.length > 0 && (root.system?.displays?.length ?? 0) > 1;
        root.displays.change({ [s.name]: root.bestFor(s, main, ask) }, main?.name ?? s.name);
        if (ask)
            root.question = { key: s.key, name: s.model || s.name, connector: s.name, kind };
        else
            confirm.restart();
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
        root.busy = true;
        unbusy.restart();
        const s = root.list.find(s => s.name === q.connector);
        if (root.displays.asking) {
            root.displays.keep();
        } else if (s) {
            // Too late: it went back to the careful mode, which is kept
            const main = root.list.find(o => o.name === root.displays.main && o !== s);
            root.displays.change({ [s.name]: root.bestFor(s, main, false) }, root.displays.main);
            confirm.restart();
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

    function restoreScreen(s: var, old: var): void {
        if (typeof old.brightness === "number" && root.brightness?.canSet?.(s.name) && Math.abs(root.brightness.levelFor(s.name) - old.brightness) > 0.02)
            root.brightness.setLevel(s.name, old.brightness);
        if (typeof old.wallpaper === "string" && root.wallpaper?.active !== false) {
            const now = root.wallpaper?.hasScreenOverride(s.name) ? root.wallpaper.forScreen(s.name) : "";
            if (old.wallpaper === "" && now !== "")
                root.wallpaper.clearScreen(s.name, true);
            else if (old.wallpaper !== now)
                root.wallpaper?.setWallpaper(old.wallpaper, s.name, true);
        }
        if (typeof old.bar === "boolean" && root.taskbar) {
            const hidden = root.taskbar.get("hiddenScreens");
            if (hidden.includes(s.name) === old.bar)
                root.taskbar.set("hiddenScreens", old.bar ? hidden.filter(n => n !== s.name) : [...hidden, s.name]);
        }
        // One night light for all: the main screen decides
        if (typeof old.night === "boolean" && s.name === root.displays.main && root.system?.hasNightLight && root.system.nightLight !== old.night)
            root.system.setNightLight(old.night);
        const out = old.sound ? root.sinks.find(n => n.name === old.sound) : null;
        if (out && !root.wasHere.includes(s.key))
            root.useSink(out);
    }

    function forgetScreen(key: string): void {
        const screens = Object.assign({}, root.kept.screens);
        delete screens[key];
        const without = sets => root.gather(Object.entries(sets ?? {}).filter(([name]) => !name.split(" + ").includes(key)));
        root.keep({ screens, sets: without(root.kept.sets) });
        if (!root.displays?.stored || !root.displays.write)
            return;
        const modes = Object.assign({}, root.displays.stored.screens);
        delete modes[key];
        root.displays.write(Object.assign({}, root.displays.stored, { screens: modes, sets: without(root.displays.stored.sets) }));
    }

    function renameScreen(key: string, title: string): void {
        root.change("screens", key, { title: title.trim() });
    }

    // For the page: [{ key, name, kind, here, facts: [text] }], those that are here first
    readonly property var screens: Object.entries(root.kept.screens ?? {}).map(([key, s]) => {
        const mode = root.displays?.stored?.screens?.[key];
        const facts = [];
        if (mode)
            facts.push(`${mode.width} × ${mode.height}`, root.tr("%1 Hz").arg(Math.round(mode.rate)), `${Math.round(mode.scale * 100)}%`);
        if (typeof s.brightness === "number")
            facts.push(root.tr("Brightness %1%").arg(Math.round(s.brightness * 100)));
        if (s.wallpaper)
            facts.push(root.tr("Its own wallpaper"));
        if (s.bar === false)
            facts.push(root.tr("No taskbar"));
        if (s.night)
            facts.push(root.tr("Night light"));
        if (s.mode)
            facts.push(({ extend: root.tr("Extend"), duplicate: root.tr("Duplicate"), first: root.tr("PC screen only"), second: root.tr("Second screen only") })[s.mode] ?? "");
        return { key, name: s.title || s.name || key, kind: s.kind ?? "monitor", mode: s.mode ?? "", here: root.here.includes(key), facts: facts.filter(Boolean) };
    }).sort((a, b) => Number(b.here) - Number(a.here) || a.name.localeCompare(b.name))

    function setMode(key: string, mode: string): void {
        root.change("screens", key, { mode });
        // Chosen again for the screen: what single sets had goes
        const sets = root.gather(Object.entries(root.kept.sets ?? {}).filter(([name]) => !name.split(" + ").includes(key)));
        root.keep({ sets });
        if (root.here.includes(key))
            root.look();
    }

    // --- What the user changes is kept -------------------------------------------------------------

    property string lastMain: ""
    property var wasHere: []

    function learnScreens(what: string): void {
        if (root.busy || !root.displays?.free)
            return;
        for (const s of root.list) {
            const old = root.kept.screens?.[s.key];
            if (!old)
                continue;
            const now = what === "wallpaper" ? (root.wallpaper.hasScreenOverride(s.name) ? root.wallpaper.forScreen(s.name) : "")
                : what === "bar" ? !root.taskbar.get("hiddenScreens").includes(s.name) : root.system.nightLight;
            // Never different from the rest: nothing to keep
            if (old[what] !== now && !(old[what] === undefined && (now === "" || what === "bar" && now === true || what === "night" && now === false)))
                root.change("screens", s.key, { [what]: now });
        }
    }

    Connections {
        target: root.wallpaper
        ignoreUnknownSignals: true

        function onScreenWallpapersChanged(): void {
            root.learnScreens("wallpaper");
        }
    }

    Connections {
        target: root.taskbar
        ignoreUnknownSignals: true

        function onChanged(): void {
            root.learnScreens("bar");
        }
    }

    Connections {
        target: root.brightness
        ignoreUnknownSignals: true

        function onLevelChanged(screenName: string): void {
            const s = root.list.find(s => s.name === screenName);
            if (!root.busy && s && root.kept.screens?.[s.key] && root.brightness.canSet?.(screenName))
                root.change("screens", s.key, { brightness: Math.round(root.brightness.levelFor(screenName) * 100) / 100 });
        }
    }

    Connections {
        target: root.system
        ignoreUnknownSignals: true

        function onNightLightChanged(): void {
            root.learnScreens("night");
        }

        // Pulling a screen out or reading the configuration again changes it too: those stop this timer
        function onDisplayModeChanged(): void {
            if (!root.displays?.trying && !root.busy && root.setKey !== "" && !(root.system.displayMode === "extend" && Date.now() - root.shaken < 1000))
                chosen.restart();
        }
    }

    Connections {
        target: root.displays
        ignoreUnknownSignals: true

        function onModeKept(screens: string, mode: string): void {
            if (screens !== "")
                root.change("sets", screens, { mode });
        }
    }

    // When a screen went away or the configuration was read again
    property real shaken: 0

    Timer {
        id: chosen

        interval: 1200
        onTriggered: root.change("sets", root.setKey, { mode: root.system.displayMode })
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
        const outer = root.here.filter(k => root.kept.screens?.[k]?.kind !== "panel");
        return /hdmi|displayport/i.test(name) && outer.length === 1 ? `${name} @ ${outer[0]}` : name;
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
        const sound = Object.assign({}, root.kept.sound);
        delete sound[id];
        root.keep({ sound });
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

    // What a place can set, and how it is now
    readonly property var now: ({
            main: root.list.find(s => s.name === root.displays?.main)?.key ?? "",
            sound: String(root.sink?.name ?? ""),
            wallpaper: String(root.wallpaper?.current ?? ""),
            power: root.power?.hasProfiles ? root.power.profile : "",
            charge: root.battery?.available ? root.battery.limit : -1,
            saver: root.power?.hasBattery ? root.power.saverBelow : -1,
            printer: (root.printers?.printers ?? []).find(p => p.default)?.name ?? "",
            bar: root.taskbar ? JSON.stringify(root.taskbar.stored) : ""
        })

    // [{ key, title }] that make sense on this computer
    readonly property var placeParts: [
        { key: "main", title: root.tr("Main display") },
        { key: "sound", title: root.tr("Sound output") },
        { key: "wallpaper", title: root.tr("Wallpaper") },
        { key: "power", title: root.tr("Power mode") },
        { key: "charge", title: root.tr("Charge limit") },
        { key: "saver", title: root.tr("Energy saver") },
        { key: "printer", title: root.tr("Default printer") },
        { key: "bar", title: root.tr("Taskbar") }
    ].filter(p => root.now[p.key] !== "" && root.now[p.key] !== -1 || root.places.some(q => p.key in (q.set ?? {})))

    function valueText(key: string, value: var): string {
        if (value === undefined || value === "" || value === -1)
            return "";
        switch (key) {
        case "main":
            return root.screens.find(s => s.key === value)?.name ?? "";
        case "sound":
            return String(root.sinks.find(n => n.name === value)?.description ?? root.kept.sound?.[value]?.title ?? value);
        case "wallpaper":
            return String(value).split("/").pop();
        case "power":
            return ({ "power-saver": root.tr("Best power efficiency"), balanced: root.tr("Balanced"), performance: root.tr("Best performance") })[value] ?? "";
        case "charge":
            return value === 100 ? root.tr("Off") : `${value}%`;
        case "saver":
            return value === 0 ? root.tr("Never") : root.tr("Below %1%").arg(value);
        case "bar":
            return root.tr("As it is there");
        }
        return String(value);
    }

    // Several marks: the place with most of them. A laptop alone says nothing about where it is
    function findPlace(): var {
        const outer = root.here.some(k => root.kept.screens?.[k]?.kind !== "panel");
        const same = (a, b) => a.length === b.length && a.every(k => b.includes(k));
        const points = p => (outer && p.screens?.length > 0 && same(p.screens, root.here) ? 4 : 0)
            + (p.dock && root.docks.includes(p.dock) ? 2 : 0) + (p.network && p.network === root.network ? 1 : 0);
        return root.places.map(p => ({ p, n: points(p) })).filter(e => e.n > 0).sort((a, b) => b.n - a.n)[0]?.p ?? null;
    }

    function applyPlace(): void {
        const p = root.findPlace();
        const id = p?.id ?? "";
        if (id === root.placeId)
            return;
        root.placeId = id;
        const set = p?.set ?? {};
        const main = root.list.find(s => s.key === set.main);
        if (main)
            root.displays.setMain(main.name);
        if (set.sound)
            root.useSink(root.sinks.find(n => n.name === set.sound) ?? null);
        if (set.wallpaper && set.wallpaper !== root.wallpaper?.current)
            root.wallpaper?.setWallpaper(set.wallpaper, "", true);
        if (set.power && root.power?.hasProfiles)
            root.power.setProfile(set.power);
        if (Number.isInteger(set.charge) && root.battery?.available && set.charge !== root.battery.limit)
            root.battery.setLimit(set.charge);
        if (Number.isInteger(set.saver))
            root.power?.setSaverBelow?.(set.saver);
        if (set.printer)
            root.printers?.setDefault(set.printer);
        if (set.bar && root.taskbar && set.bar !== root.now.bar) {
            try {
                root.taskbar.restore(JSON.parse(set.bar));
                root.taskbar.changed();
            } catch (e) {}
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
            const set = Object.assign({}, root.place.set);
            for (const key of Object.keys(set)) {
                if (root.now[key] !== "" && root.now[key] !== -1 && root.now[key] !== undefined)
                    set[key] = root.now[key];
            }
            if (JSON.stringify(set) !== JSON.stringify(root.place.set))
                root.changePlace(root.placeId, { set });
        }
    }

    function changePlace(id: string, values: var): void {
        root.keep({ places: root.places.map(p => p.id === id ? Object.assign({}, p, values) : p) });
    }

    readonly property bool canAddPlace: root.place === null && (root.network !== "" || root.docks.length > 0 || root.here.some(k => root.kept.screens?.[k]?.kind !== "panel"))

    // kind: "home", "school", "work" or "other"
    function addPlace(name: string, kind: string): void {
        const outer = root.here.some(k => root.kept.screens?.[k]?.kind !== "panel");
        const id = Date.now().toString(36);
        root.keep({ places: [...root.places, { id, name: name.trim(), kind, screens: outer ? root.here : [], network: root.network, dock: root.docks[0] ?? "", set: {} }] });
        root.placeId = id;
    }

    // What this place is known by, renewed: another router, another screen
    function hereIs(id: string): void {
        const outer = root.here.some(k => root.kept.screens?.[k]?.kind !== "panel");
        root.changePlace(id, { screens: outer ? root.here : [], network: root.network, dock: root.docks[0] ?? "" });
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
        const set = Object.assign({}, p.set);
        delete set[key];
        if (on)
            set[key] = root.now[key];
        root.changePlace(id, { set });
    }

    function marks(p: var): string {
        return [p.screens?.length > 0 ? p.screens.map(k => root.screens.find(s => s.key === k)?.name ?? root.tr("Display")).join(" + ") : "", p.dock ? root.tr("Dock") : "", p.network ? root.tr("Network") : ""].filter(Boolean).join(", ");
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
        const input = Object.assign({}, root.kept.input);
        delete input[name];
        root.keep({ input });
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
        const lines = [];
        const add = (name, parts) => {
            // The names go into Lua
            if (/^[\w .:()+-]+$/.test(name) && parts.length > 0)
                lines.push(`hl.device({ name = "${name}", ${parts.join(", ")} })`);
        };
        const mouse = root.devices.some(d => d.kind === "mouse");
        const pads = root.devices.filter(d => d.kind === "touchpad").map(d => d.name);
        const names = Object.keys(root.kept.input ?? {}).concat(pads).filter((n, i, all) => all.indexOf(n) === i);
        for (const name of names) {
            const k = root.inputOf(name);
            const parts = [];
            if (typeof k.speed === "number")
                parts.push(`sensitivity = ${Math.max(-1, Math.min(1, k.speed)).toFixed(2)}`);
            if (typeof k.natural === "boolean")
                parts.push(`natural_scroll = ${k.natural}`);
            if (/^[a-z]{2,10}$/.test(k.layout ?? ""))
                parts.push(`kb_layout = "${k.layout}"`);
            if (pads.includes(name) && "padOff" in root.kept)
                parts.push(`enabled = ${root.inputs?.values?.touchpad !== false && !(root.padOff && mouse)}`);
            add(name, parts);
        }
        if (lines.length > 0)
            Quickshell.execDetached(["hyprctl", "eval", lines.join(" ")]);
    }

    Process {
        id: deviceReader

        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const all = JSON.parse(text);
                    const skip = /virtual|power-button|sleep-button|video-bus|consumer-control|system-control|hotkeys|lid-switch|trackpoint/i;
                    const title = name => name.replace(/-+/g, " ").replace(/\b\w/g, c => c.toUpperCase());
                    const pointers = (all.mice ?? []).map(m => m.name).filter(n => !skip.test(n));
                    const boards = (all.keyboards ?? []).map(k => k.name).filter(n => !skip.test(n) && !pointers.includes(n));
                    root.devices = pointers.map(name => ({ name, title: title(name), kind: /touchpad|trackpad/i.test(name) ? "touchpad" : "mouse" }))
                        .concat(boards.map(name => ({ name, title: title(name), kind: "keyboard" })));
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
        if (writer.running)
            return;
        writer.command = ["python3", root.script, "export", hide ? "1" : "0"];
        writer.running = true;
        writer.write(JSON.stringify({ displays: root.displays?.stored ?? {}, known: root.kept }));
        writer.stdinEnabled = false;
    }

    // What is here already wins; the file adds the rest
    function importFile(path: string): void {
        helper.call(["import", path], said => {
            root.failed = !said.ok;
            root.message = said.ok ? root.tr("The known screens and places were added.") : said.error;
            if (!said.ok)
                return;
            const both = (a, b) => Object.assign({}, a, b);
            if (root.displays?.write) {
                const mine = root.displays.stored;
                root.displays.write(Object.assign({}, mine, { screens: both(said.displays.screens, mine.screens), sets: both(said.displays.sets, mine.sets) }));
            }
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
        const swap = data => {
            const text = JSON.stringify(data);
            if (!text.includes(mark))
                return null;
            const next = JSON.parse(text.split(mark).join(JSON.stringify(key).slice(1, -1)));
            if (next.sets)
                next.sets = root.gather(Object.entries(next.sets).map(([name, v]) => [name.split(" + ").sort().join(" + "), v]));
            return next;
        };
        const mine = swap(root.kept);
        if (mine)
            root.keep(mine);
        const modes = root.displays?.write ? swap(root.displays.stored) : null;
        if (modes) {
            root.displays.write(modes);
            root.displays.restore();
        }
    }

    readonly property string script: Qt.resolvedUrl("known.py").toString().replace(/^file:\/\//, "")

    Process {
        id: writer

        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const said = JSON.parse(text);
                    root.failed = !said.ok;
                    root.message = said.ok ? root.tr("Saved as %1").arg(said.path) : said.error;
                    root.findFiles();
                } catch (e) {}
            }
        }
        onExited: writer.stdinEnabled = true // qmllint disable signal-handler-parameters
    }

    // --- Events --------------------------------------------------------------------------------------

    HelperProcess {
        id: helper

        script: "known.py"
    }

    // Several events in one second are one. After displays.qml (800 ms), which sets modes and places
    Timer {
        id: soon

        interval: 900
        onTriggered: helper.call(["look"], said => {
            if (said.ok) {
                root.seen = said.screens;
                root.network = said.network;
                root.docks = said.docks;
                const sums = root.gather(said.screens.filter(s => s.weak).map(s => [s.connector, s.sum]));
                if (root.displays && "sums" in root.displays && JSON.stringify(sums) !== JSON.stringify(root.displays.sums))
                    root.displays.sums = sums;
            }
            root.started = true;
            root.apply();
        }, null)
    }

    Timer {
        id: unbusy

        interval: 2500
        onTriggered: {
            root.busy = false;
            root.wasHere = root.here;
            root.lastMain = root.now.main;
        }
    }

    // displays.qml keeps what Hyprland says: that needs a moment after a change
    Timer {
        id: confirm

        interval: 1400
        onTriggered: root.displays.keep()
    }

    Timer {
        id: later

        property string mode: ""

        interval: 1800
        onTriggered: root.system?.setDisplayMode(later.mode)
    }

    onListChanged: {
        // The screen that was asked about is gone
        if (root.question && root.displays?.free && !root.list.some(s => s.name === root.question.connector))
            root.question = null;
    }
    onLockedChanged: {
        if (!root.locked)
            root.look();
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (["monitoradded", "monitorremoved", "configreloaded"].includes(event.name)) {
                if (event.name !== "monitoradded") {
                    root.shaken = Date.now();
                    if (root.system?.displayMode === "extend")
                        chosen.stop();
                }
                root.busy = true;
                unbusy.restart();
                // Our own switching of a screen comes here too; duplicated it stays as it is
                root.look();
            }
        }
    }

    // Docks, mice and routers say it themselves. Only when something depends on them
    Process {
        running: root.started && (root.padOff || root.places.some(p => p.dock))
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device", "--subsystem-match=thunderbolt", "--subsystem-match=input"]
        stdout: SplitParser {
            onRead: line => {
                if (/ (add|remove) /.test(line))
                    root.look();
            }
        }
    }

    Process {
        running: root.started && root.places.some(p => p.network)
        command: ["ip", "monitor", "route"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("default"))
                    root.look();
            }
        }
    }

    FileView {
        id: store

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/known.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (data && typeof data === "object" && !root.started)
                    root.kept = data;
            } catch (e) {}
        }
    }

    Component.onCompleted: root.look()
}
