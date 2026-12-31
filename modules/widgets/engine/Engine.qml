// SPDX-License-Identifier: GPL-3.0-or-later
// What the user's widgets are, where they lie and what they keep. One for the whole shell; a style only draws a frame.
// The file: STATE/muda/widgets.json { version, items: [{ key, id, size, settings, board, desktop }], data: { widget: ... } }
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../kit" as Kit

Scope {
    id: root

    required property var services
    // Colours of Caelestia's own look; null: the ones of the prototype
    property var palette: null
    property bool locked: false
    // Energy saver: nothing on the desktop moves or asks; with glances for two seconds of each minute
    property bool still: false
    property bool glances: false
    property bool glance: false

    readonly property string home: Quickshell.env("HOME")
    readonly property string folder: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
    readonly property string ownFolder: `${Quickshell.env("MUDA_USER_DIR") || (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/muda"}/widgets`
    readonly property string stateFolder: `${Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state"}/muda`

    // Every widget there is: what widget.json says, and id, folder, icon, user
    property var catalog: []
    property var items: []
    property var data: ({})
    property bool loaded: false
    // A file of a newer version or a damaged one that could not be put aside: never written over
    property bool readOnly: false
    readonly property bool ready: root.loaded && root.catalog.length > 0

    property int boards: 0 // open ones
    readonly property bool wanted: root.boards > 0 || root.arranging || root.desktopKeys.length > 0
    readonly property var boardKeys: root.items.filter(i => i.board && root.info(i.id)).map(i => i.key)
    // From the lowest to the one on top: the one touched last (`order`)
    readonly property var desktopKeys: root.items.filter(i => i.desktop && root.belongs(i) && root.info(i.id)).sort((a, b) => (a.desktop.order ?? 0) - (b.desktop.order ?? 0)).map(i => i.key)

    readonly property string worn: String(root.services?.setups?.style ?? (root.look.profile || "default"))

    function belongs(item: var): bool {
        return !item.of || item.of === root.worn;
    }

    function above(): int {
        return Math.max(0, ...root.items.map(i => i.desktop?.order ?? 0)) + 1;
    }

    function raise(key: string): void {
        const i = root.item(key);
        if (i?.desktop && root.desktopKeys[root.desktopKeys.length - 1] !== key)
            root.change(key, { desktop: Object.assign({}, i.desktop, { order: root.above() }) });
    }

    readonly property Look look: Look {
        services: root.services
        palette: root.palette
    }

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function info(id: string): var {
        return root.catalog.find(w => w.id === id) ?? null;
    }

    // Free ones have measures of their own
    function measure(id: string, size: string): size {
        const w = root.info(id);
        return w?.free ? Qt.size(w.width * (w.grid || 1), w.height * (w.grid || 1)) : Qt.size(root.look.cardWidth, root.look.heightOf(size));
    }

    function item(key: string): var {
        return root.items.find(i => i.key === key) ?? null;
    }

    function defaults(id: string): var {
        const out = {};
        for (const s of root.info(id)?.settings ?? [])
            out[s.key] = s.default;
        return out;
    }

    function change(key: string, what: var): void {
        root.items = root.items.map(i => i.key === key ? Object.assign({}, i, what) : i);
        root.write();
    }

    function add(id: string, size: string, settings: var): string {
        const w = root.info(id);
        if (!w)
            return "";
        const key = `${id}-${Date.now().toString(36)}`;
        root.items = [...root.items, { key, id, size: w.sizes.includes(size) ? size : w.sizes[0], settings: settings ?? {}, board: true, desktop: null }];
        root.write();
        return key;
    }

    // Off the board; gone when it is not on the desktop either
    function remove(key: string): void {
        if (root.item(key)?.desktop)
            root.change(key, { board: false });
        else
            root.forget(key);
    }

    function forget(key: string): void {
        root.items = root.items.filter(i => i.key !== key);
        root.write();
    }

    function resize(key: string, size: string): void {
        root.change(key, { size });
    }

    // In the place of another one on the board
    function move(key: string, before: string): void {
        const from = root.items.findIndex(i => i.key === key);
        const to = root.items.findIndex(i => i.key === before);
        if (from < 0 || to < 0 || from === to)
            return;
        const next = [...root.items];
        next.splice(to, 0, next.splice(from, 1)[0]);
        root.items = next;
        root.write();
    }

    function set(key: string, name: string, value: var): void {
        const i = root.item(key);
        if (i)
            root.change(key, { settings: Object.assign({}, i.settings, { [name]: value }) });
    }

    function pin(key: string, screen: string): void {
        const others = root.items.filter(i => i.desktop?.screen === screen).length;
        root.change(key, { desktop: { screen, room: root.rooms[screen], x: 760 + others % 3 * 312, y: 80 + Math.floor(others / 3) * 158, order: root.above() } });
    }

    // --- Arranging the desktop (Arrange.qml) ---

    property bool arranging: false
    property bool adjusting: false // the wallpaper (Backdrop.qml)
    property var before: [] // what the desktop was, for Undo
    readonly property bool zoomed: root.items.some(i => (i.desktop?.zoom ?? 1) !== 1)

    function arrange(on: bool): void {
        root.before = [];
        root.arranging = on && root.ready && !root.locked;
    }

    function remember(): void {
        root.before = [...root.before.slice(-29), root.items];
    }

    function undo(): void {
        if (root.before.length === 0)
            return;
        root.items = root.before[root.before.length - 1];
        root.before = root.before.slice(0, -1);
        root.write();
    }

    // Ready-made desktops: widget, size, x, y, dress, zoom. A place up to 1 is a part of the free room, else pixels; less than
    // 0 counts from the right. `upright` has the same widgets in the same order
    readonly property var layouts: [
        { name: "Clock", items: [["bigclock", "medium", 0.5, 0.35, "bare", 2]],
          upright: { stage: [1080, 1920], items: [["bigclock", "medium", 0.5, 200, "bare", 2.6]] } },
        { name: "Sky", items: [["bigclock", "small", -56, 48, "bare", 1.6]],
          upright: { stage: [1080, 1920], items: [["bigclock", "small", 0.5, 60, "bare", 2]] } },
        { name: "Corner", items: [["bigclock", "small", 40, 40, "bare", 1.5], ["weather", "small", 40, 272, "bare", 1], ["music", "small", 40, 430, "glass", 1]],
          upright: { stage: [1080, 1920], items: [["bigclock", "small", 100, 60, "bare", 2], ["weather", "small", 100, 376, "bare", 1.5], ["music", "small", 100, 619, "glass", 1.5]] } },
        { name: "Dashboard", items: [["bigclock", "small", -24, 24, "glass", 1], ["weather", "medium", -24, 182, "glass", 1], ["performance", "medium", -24, 498, "glass", 1], ["calendar", "medium", -336, 24, "glass", 1], ["todo", "medium", -336, 340, "glass", 1]],
          upright: { stage: [1080, 1920], items: [["bigclock", "small", 0.5, 120, "glass", 1.8], ["weather", "medium", 108, 430, "glass", 1.4], ["performance", "medium", 108, 880, "glass", 1.4], ["calendar", "medium", -108, 430, "glass", 1.4], ["todo", "medium", -108, 880, "glass", 1.4]] } },
        // Free ones: the same in every style
        { name: "Horizon", items: [["horizon", "", 0.5, 0.36, "bare", 1.2], ["bars", "", 0.5, 1, "bare", 1]],
          upright: { stage: [1080, 1920], items: [["horizon", "", 0.5, 380, "bare", 1.1], ["bars", "", 0.5, 1560, "bare", 1.25]] } },
        { name: "Elegance", items: [["elegance", "", 60, 60, "bare", 1.2], ["playing", "", 60, 1, "bare", 0.9], ["rings", "", -60, 1, "bare", 0.9]],
          upright: { stage: [1080, 1920], items: [["elegance", "", 0.5, 180, "bare", 1.8], ["playing", "", 0.5, 1560, "bare", 1.2], ["rings", "", 0.5, 1230, "bare", 1.55]] } },
        { name: "Blocks", items: [["blockclock", "", 0.5, 0.08, "bare", 1], ["blockhud", "", 0.5, 1, "bare", 1], ["blockweather", "", -32, 32, "bare", 1], ["blockbars", "", -32, 216, "bare", 0.67], ["blockmusic", "", -32, 356, "bare", 0.67]],
          upright: { stage: [1080, 1920], items: [["blockclock", "", 0.5, 140, "bare", 1.5], ["blockhud", "", 0.5, 1580, "bare", 1.5], ["blockweather", "", 0.5, 480, "bare", 1.5], ["blockbars", "", 0.5, 1090, "bare", 1.5], ["blockmusic", "", 0.5, 1390, "bare", 1.5]] } },
        { name: "Night city", items: [["cyberclock", "", 48, 48, "bare", 1.2], ["cyberstats", "", -48, 48, "bare", 1], ["cybermusic", "", 48, -32, "bare", 1.1], ["cyberweather", "", -48, -32, "bare", 1]],
          upright: { stage: [1080, 1920], items: [["cyberclock", "", 0.5, 140, "bare", 2], ["cyberstats", "", -110, 500, "bare", 1.25], ["cybermusic", "", 0.5, 1540, "bare", 1.87], ["cyberweather", "", 110, 500, "bare", 1.25]] } },
        { name: "Hextech", items: [["hexclock", "", 0.5, 0.1, "bare", 1.3], ["hexstats", "", -40, 1, "bare", 1.1], ["hexmusic", "", 40, 1, "bare", 1.1]],
          upright: { stage: [1080, 1920], items: [["hexclock", "", 0.5, 140, "bare", 1.5], ["hexstats", "", 0.5, 1130, "bare", 1.9], ["hexmusic", "", 0.5, 1540, "bare", 1.6]] } },
        { name: "Undercity", items: [["undercity", "", 48, 48, "bare", 1.3], ["visualizer", "", 0.5, 1, "bare", 0.9]],
          upright: { stage: [1080, 1920], items: [["undercity", "", 0.5, 160, "bare", 1.65], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
        { name: "Flip clock", items: [["flipclock", "", 0.5, 0.3, "bare", 1.5], ["visualizer", "", 0.5, 1, "bare", 0.9]],
          upright: { stage: [1080, 1920], items: [["flipclock", "", 0.5, 300, "bare", 2.2], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
        { name: "Reactor", items: [["reactor", "", -64, 0.4, "bare", 1.4], ["horizon", "", 64, 64, "bare", 0.8], ["playing", "", 64, -32, "bare", 0.8]],
          upright: { stage: [1080, 1920], items: [["reactor", "", 0.5, 620, "bare", 2], ["horizon", "", 0.5, 160, "bare", 1.1], ["playing", "", 0.5, 1560, "bare", 1.4]] } },
        { name: "Phantom", items: [["phantom", "", 40, 40, "bare", 1.4], ["visualizer", "", 40, 1, "bare", 0.8]],
          upright: { stage: [1080, 1920], items: [["phantom", "", 0.5, 160, "bare", 2], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
        // The home of glyph-rice, in pixels of a screen of the size in `stage`; larger or smaller with the screen
        { name: "Dots", stage: [1920, 1080], items: [["dotclock", "", 182, 150, "bare", 1], ["dothello", "", 188, 560, "bare", 1],
            ["dotweather", "", -560, 150, "bare", 1], ["dotdate", "", -320, 150, "bare", 1], ["dotring", "", -80, 150, "bare", 1],
            ["dotmusic", "", -320, 390, "bare", 1], ["dotsystem", "", -80, 630, "bare", 1]],
          low: { stage: [1920, 1080], items: [["dotclock", "", 182, 80, "bare", 1], ["dothello", "", 188, 490, "bare", 1],
            ["dotweather", "", -560, 80, "bare", 1], ["dotdate", "", -320, 80, "bare", 1], ["dotring", "", -80, 80, "bare", 1],
            ["dotmusic", "", -320, 314, "bare", 1], ["dotsystem", "", -80, 548, "bare", 1]] },
          upright: { stage: [1080, 1920], items: [["dotclock", "", 130, 150, "bare", 1], ["dothello", "", 136, 560, "bare", 1],
            ["dotweather", "", 136, 830, "bare", 1], ["dotdate", "", 376, 830, "bare", 1], ["dotring", "", 616, 830, "bare", 1],
            ["dotmusic", "", 136, 1070, "bare", 1], ["dotsystem", "", 136, 1310, "bare", 1]] } },
        { name: "Retro", items: [["retrowindow", "", 0.5, 0.35, "bare", 1.5]],
          upright: { stage: [1080, 1920], items: [["retrowindow", "", 0.5, 400, "bare", 2.5]] } }
    ]

    // Pixel art grows by whole pixels
    function fit(info: var, zoom: real): real {
        if (info?.grid)
            return Math.max(1, Math.min(9, Math.round(zoom * info.grid))) / info.grid;
        return Math.max(0.4, Math.min(3, Math.round(zoom * 20) / 20));
    }

    function at(place: real, room: real, length: real): int {
        return Math.round(place < 0 ? room - length + place : place <= 1 ? (room - length) * place : place);
    }

    function planFor(layout: var, room: size): var {
        if (room.height > room.width)
            return layout.upright ?? layout;
        return room.height / room.width < 0.6 ? layout.low ?? layout : layout;
    }

    // Where each widget of a layout goes on a screen of this size: [{ id, size, x, y, dress, zoom }]
    function spread(layout: var, room: size): var {
        const plan = root.planFor(layout, room);
        if (plan.stage) {
            const s = Math.min(room.width / plan.stage[0], room.height / plan.stage[1]);
            const part = place => place > 0 && place <= 1 ? place : place * s;
            return plan.items.map(([id, size, x, y, dress, zoom]) => {
                const own = root.measure(id, size);
                const z = root.info(id)?.grid ? root.fit(root.info(id), zoom * s) : zoom * s;
                return { id, size, dress, zoom: z, x: root.at(part(x), room.width, own.width * z), y: root.at(part(y), room.height, own.height * z) };
            });
        }
        return plan.items.map(([id, size, x, y, dress, zoom]) => {
            const own = root.measure(id, size);
            const z = root.fit(root.info(id), Math.min(zoom, room.width * 0.86 / own.width));
            return { id, size, dress, zoom: z, x: root.at(x, room.width, own.width * z), y: root.at(y, room.height - 72, own.height * z) };
        });
    }

    // `of`: the style that brought it by itself; the first setup of another style begins without it
    function lay(name: string, screen: var, of: var): void {
        const layout = root.layouts.find(l => l.name === name);
        if (!layout || !screen)
            return;
        root.clearDesktop(screen.name);
        root.spread(layout, Qt.size(screen.width, screen.height)).forEach((i, n) => root.addToDesktop(i.id, i.size, screen.name, Object.assign(i, { of, plan: [name, n] })));
    }

    // --- Another size of the screen: `room` [width, height] a place was chosen for, `home` that place while it is another one,
    // `places` { upright, wide } the last one chosen by hand on a screen of each shape ---

    readonly property var rooms: {
        const out = {};
        for (const s of Quickshell.screens)
            out[s.name] = [s.width, s.height];
        return out;
    }
    property var roomsBefore: ({})

    onRoomsChanged: turned.restart()
    onReadyChanged: turned.restart()

    Timer {
        interval: root.glance ? 2000 : 58000
        repeat: true
        running: root.still && root.glances
        onTriggered: root.glance = !root.glance
        onRunningChanged: root.glance = false
    }

    Timer {
        id: turned

        interval: 200
        onTriggered: root.refit()
    }

    function planned(plan: var, room: var): var {
        const layout = root.layouts.find(l => l.name === plan?.[0]);
        return layout ? root.spread(layout, Qt.size(room[0], room[1]))[plan[1]] ?? null : null;
    }

    function shape(room: var): string {
        return room[1] > room[0] ? "upright" : "wide";
    }

    function scaled(place: var, room: var): var {
        const s = Math.min(room[0] / place.room[0], room[1] / place.room[1]);
        return { x: Math.round(place.x * s), y: Math.round(place.y * s), zoom: place.zoom * s };
    }

    function fitted(d: var, untouched: bool): var {
        const room = root.rooms[d.screen];
        const home = d.home ?? { x: d.x, y: d.y, zoom: d.zoom ?? 1, room: d.room ?? root.roomsBefore[d.screen] ?? room };
        const now = d.home ? d.room : home.room;
        if (!room)
            return d;
        if (now.join() === room.join()) {
            const plan = untouched && !d.home ? root.planned(d.plan, room) : null;
            return plan && (plan.x !== d.x || plan.y !== d.y || plan.zoom !== d.zoom) ? Object.assign({}, d, { x: plan.x, y: plan.y, zoom: plan.zoom }) : d;
        }
        if (home.room.join() === room.join())
            return Object.assign({}, d, home, { home: undefined });
        const own = d.places?.[root.shape(room)];
        if (own)
            return Object.assign({}, d, root.scaled(own, room), { room, home: own.room.join() === room.join() ? undefined : own });
        const to = (untouched ? root.planned(d.plan, room) : null) ?? root.scaled(home, room);
        return Object.assign({}, d, { x: to.x, y: to.y, zoom: to.zoom, room, home });
    }

    function refit(): void {
        if (!root.ready)
            return;
        const touched = root.items.filter(i => i.desktop && !i.desktop.plan).map(i => i.desktop.screen);
        const next = root.items.map(i => {
            const desktop = i.desktop ? root.fitted(i.desktop, !touched.includes(i.desktop.screen)) : null;
            return desktop === i.desktop || !desktop ? i : Object.assign({}, i, { desktop });
        });
        root.roomsBefore = Object.assign({}, root.roomsBefore, root.rooms);
        if (next.every((i, n) => i === root.items[n]))
            return;
        root.items = next;
        root.write();
    }

    function settleAll(screen: string): void {
        root.items = root.items.map(i => i.desktop?.home && i.desktop.screen === screen ? Object.assign({}, i, { desktop: root.settled(Object.assign({}, i.desktop)) }) : i);
    }

    function settled(desktop: var): var {
        const room = root.rooms[desktop.screen];
        const places = Object.assign({}, desktop.places);
        for (const place of [desktop.home, { x: desktop.x, y: desktop.y, zoom: desktop.zoom ?? 1, room }])
            if (place?.room)
                places[root.shape(place.room)] = place;
        return Object.assign(desktop, { room, places, home: undefined, plan: undefined });
    }

    // On the desktop only: { x, y, dress, zoom, of }
    function addToDesktop(id: string, size: string, screen: string, at: var): string {
        const w = root.info(id);
        if (!w)
            return "";
        const key = `${id}-${Date.now().toString(36)}${root.items.length}`;
        root.items = [...root.items, { key, id, size: w.sizes.includes(size) ? size : w.sizes[0], settings: at.settings ?? {}, board: false, of: at.of,
            desktop: { screen, x: at.x, y: at.y, dress: at.dress ?? "card", zoom: at.zoom ?? 1, order: root.above(), room: root.rooms[screen], plan: at.plan } }];
        root.write();
        return key;
    }

    // dress ("card", "glass", "bare"), zoom, screen
    function wear(key: string, what: var): void {
        const i = root.item(key);
        if (!i?.desktop)
            return;
        const desktop = Object.assign({}, i.desktop, what);
        if ("screen" in what) {
            const room = root.rooms[what.screen];
            const places = root.settled(Object.assign({}, i.desktop)).places;
            const own = room ? places[root.shape(room)] : null;
            Object.assign(desktop, { places, home: undefined }, own ? root.scaled(own, room) : {});
        }
        if ("zoom" in what || "screen" in what)
            root.settleAll(i.desktop.screen);
        root.change(key, { desktop: "zoom" in what || "screen" in what ? root.settled(desktop) : desktop });
    }

    // All of them at once: another setup (services/setups.qml). What the widgets keep - alarms, tasks - stays
    // Version 1 kept "undefined" as the style of a layout chosen by hand, and nothing of it was seen
    function sound(items: var): var {
        return items.filter(i => i && i.key && i.id).map(i => i.of === "undefined" ? Object.assign({}, i, { of: undefined }) : i);
    }

    function bring(items: var): void {
        root.arrange(false);
        root.items = root.sound(items);
        root.refit();
        root.write();
    }

    function clearDesktop(screen: string): void {
        root.items = root.items.filter(i => i.board || i.desktop?.screen !== screen).map(i => i.desktop?.screen === screen ? Object.assign({}, i, { desktop: null }) : i);
        root.write();
    }

    onLockedChanged: {
        if (root.locked)
            root.arrange(false);
    }

    function unpin(key: string): void {
        if (root.item(key)?.board)
            root.change(key, { desktop: null });
        else
            root.forget(key);
    }

    function place(key: string, x: real, y: real): void {
        const i = root.item(key);
        if (!i?.desktop)
            return;
        root.settleAll(i.desktop.screen);
        root.change(key, { desktop: root.settled(Object.assign({}, i.desktop, { x: Math.round(x), y: Math.round(y), fixed: undefined, order: root.above() })) });
    }

    // Where one of this size is: `fixed` [0, 0.5 or 1 across, the same down] keeps it at a side or in the middle, whatever its size
    // or the screen; else its own x and y
    function spot(desktop: var, width: real, height: real, room: size): point {
        const f = desktop.fixed;
        const x = f ? 32 + (room.width - 64 - width) * f[0] : desktop.x;
        const y = f ? (f[1] === 0.5 ? (room.height - height) / 2 : f[1] === 0 ? 32 : room.height - 80 - height) : desktop.y;
        return Qt.point(Math.round(Math.max(0, Math.min(x, room.width - width))), Math.round(Math.max(0, Math.min(y, room.height - height))));
    }

    // What all widgets of one kind share: alarms, tasks
    function store(id: string): var {
        return root.data[id] ?? ({});
    }

    function save(id: string, value: var): void {
        root.data = Object.assign({}, root.data, { [id]: value });
        root.write();
    }

    // --- Questions to widgets.py ---

    property var known: ({}) // answers, by question

    // Asks again only when the last good answer is older than `seconds`
    function ask(args: var, seconds: real, done: var): void {
        const name = args.join("\n");
        const old = root.known[name];
        if (old) {
            done(old.said);
            if (Date.now() - old.at < seconds * 1000)
                return;
        }
        question.createObject(root, { args, name, done, old: Boolean(old) });
    }

    Component {
        id: question

        Process {
            id: proc

            required property var args
            required property string name
            required property var done
            required property bool old

            running: true
            command: ["python3", "-B", `${root.folder}/widgets.py`, ...proc.args]
            stdout: StdioCollector {
                id: answer
            }
            onExited: { // qmllint disable signal-handler-parameters
                let said = { ok: false, error: "No answer" };
                try {
                    said = JSON.parse(answer.text);
                } catch (e) {}
                if (said.ok)
                    root.known[proc.name] = { at: Date.now(), said };
                // Something known stays on the screen when the network is gone
                if (said.ok || !proc.old)
                    proc.done(said);
                proc.destroy();
            }
        }
    }

    function reloadCatalog(): void {
        root.ask(["list", root.folder, root.ownFolder], 0, said => {
            if (!said.ok)
                return;
            root.look.drawn = said.icons;
            root.catalog = said.widgets;
        });
    }

    // --- File ---

    readonly property var first: [["weather", "medium"], ["calendar", "medium"], ["performance", "medium"], ["music", "small"], ["alarms", "small"], ["notes", "small"]]

    function start(): void {
        root.items = root.first.map(([id, size]) => ({ key: `${id}-1`, id, size, settings: {}, board: true, desktop: null }));
        root.loaded = true;
    }

    function write(): void {
        if (root.loaded && !root.readOnly)
            soon.restart();
    }

    function flush(): void {
        if (!soon.running)
            return;
        soon.stop();
        file.setText(JSON.stringify({ version: 1, items: root.items, data: root.data }, null, 1));
    }

    // Typing in a note is many changes
    Timer {
        id: soon

        interval: 600
        onTriggered: file.setText(JSON.stringify({ version: 1, items: root.items, data: root.data }, null, 1))
    }

    FileView {
        id: file

        path: `${root.stateFolder}/widgets.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root.loaded)
                return;
            let kept = null;
            try {
                kept = JSON.parse(text());
            } catch (e) {}
            if (!kept || !Array.isArray(kept.items)) {
                aside.setText(text());
                console.warn("widgets: widgets.json is damaged; it is kept as widgets.json.damaged");
                root.start();
                return;
            }
            root.readOnly = Number(kept.version) > 1;
            root.items = root.sound(kept.items);
            root.data = kept.data ?? {};
            root.loaded = true;
        }
        onLoadFailed: error => {
            root.readOnly = error !== FileViewError.FileNotFound;
            root.start();
        }
    }

    FileView {
        id: aside

        path: `${root.stateFolder}/widgets.json.damaged`
        preload: false
        printErrors: false
    }

    Component.onCompleted: {
        Kit.Kit.look = root.look;
        root.look.zoomed = Qt.binding(() => root.zoomed);
        root.reloadCatalog();
    }
    Component.onDestruction: root.flush()

    // The user's widgets see the kit through a link, which Qt takes for another kit
    Loader {
        active: root.catalog.some(w => w.user)
        source: active ? `file://${root.ownFolder}/kit/Join.qml` : ""
        onLoaded: item.look = Qt.binding(() => root.look)
    }

    // Timers may have ended while the shell was not there
    onLoadedChanged: Qt.callLater(root.alarms.look)

    readonly property Alarms alarms: Alarms {
        engine: root
    }

    OnDesktop {
        engine: root
    }

    LazyLoader {
        active: root.arranging

        Arrange {
            engine: root
        }
    }

    LazyLoader {
        active: root.adjusting && !root.locked

        Backdrop {
            engine: root
        }
    }

    // muda widgets arrange
    IpcHandler {
        target: "widgets"

        function arrange(): void {
            root.arrange(!root.arranging);
        }

        function adjustWallpaper(): void {
            root.adjusting = !root.adjusting;
        }
    }
}
