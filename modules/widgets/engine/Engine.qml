// SPDX-License-Identifier: GPL-3.0-or-later
// What the user's widgets are, where they lie and what they keep. One for the whole shell; a style only draws a frame.
// The file: STATE/muda/widgets.json { version, items: [{ key, id, size, settings, board, desktop }], data: { widget: ... } }
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils
import "../kit" as Kit
import "Layouts.js" as Layouts
import "Places.js" as Places

Scope {
    id: root

    required property var services
    // Colours of Caelestia's own look; null: the ones of the prototype
    property var palette: null
    property bool locked: false
    readonly property bool asleep: root.locked || root.services?.power?.screensOn === false
    // Energy saver: nothing on the desktop moves or asks; with glances for two seconds of each minute
    property bool still: false
    property bool glances: false
    property bool glance: false

    readonly property string home: Quickshell.env("HOME")
    readonly property string folder: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
    readonly property string ownFolder: `${Quickshell.env("MUDA_USER_DIR") || (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/muda"}/widgets`

    // Every widget there is: what widget.json says, and id, folder, icon, user
    property var catalog: []
    property var items: []
    property var data: ({})
    readonly property alias loaded: kept.settled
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

    function above(items: var): int {
        return Math.max(0, ...items.map(i => i.desktop?.order ?? 0)) + 1;
    }

    function raise(key: string): void {
        const i = root.item(key);
        if (i?.desktop && root.desktopKeys[root.desktopKeys.length - 1] !== key)
            root.write(root.changed(root.items, key, { desktop: Object.assign({}, i.desktop, { order: root.above(root.items) }) }));
    }

    readonly property Look look: Look {
        services: root.services
        palette: root.palette
    }

    readonly property var locale: Qt.locale(String(root.services?.i18n?.locale || "en_US"))

    function longDate(date: date): string {
        return root.locale.toString(date, root.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM");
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

    function sizeText(size: string): string {
        return ({ small: root.tr("Small"), medium: root.tr("Medium"), large: root.tr("Large") })[size] ?? size;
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

    function write(items: var): void {
        root.items = items;
        kept.change({ items });
    }

    function keep(items: var): void {
        if (root.arranging)
            root.before = [...root.before.slice(-29), root.items];
        root.write(items);
    }

    function change(key: string, what: var): void {
        root.keep(root.changed(root.items, key, what));
    }

    function changed(items: var, key: string, what: var): var {
        return items.map(i => i.key === key ? Object.assign({}, i, what) : i);
    }

    function add(id: string, size: string, settings: var): string {
        const w = root.info(id);
        if (!w)
            return "";
        const key = `${id}-${Date.now().toString(36)}`;
        root.keep([...root.items, { key, id, size: w.sizes.includes(size) ? size : w.sizes[0], settings: settings ?? {}, board: true, desktop: null }]);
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
        root.keep(root.items.filter(i => i.key !== key));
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
        root.keep(next);
    }

    function set(key: string, name: string, value: var): void {
        const i = root.item(key);
        if (!i)
            return;
        root.change(key, { settings: Object.assign({}, i.settings, { [name]: value }) });
    }

    function pin(key: string, screen: string): void {
        const others = root.items.filter(i => i.desktop?.screen === screen).length;
        root.change(key, { desktop: { screen, room: root.rooms[screen], x: 760 + others % 3 * 312, y: 80 + Math.floor(others / 3) * 158, order: root.above(root.items) } });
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

    function undo(): void {
        if (root.before.length === 0)
            return;
        root.write(root.before[root.before.length - 1]);
        root.before = root.before.slice(0, -1);
    }

    readonly property var layouts: Layouts.every()

    function fit(info: var, zoom: real): real {
        return Places.fit(info, zoom);
    }

    // Where each widget of a layout goes on a screen of this size: [{ id, size, x, y, dress, zoom }]
    function spread(layout: var, room: size): var {
        return Places.spread(layout, room, root.measure, root.info);
    }

    // `of`: the style that brought it by itself; the first setup of another style begins without it
    function lay(name: string, screen: var, of: var): void {
        const layout = root.layouts.find(l => l.name === name);
        if (!layout || !screen)
            return;
        root.keep(root.spread(layout, Qt.size(screen.width, screen.height)).reduce((all, i, n) => root.joined(all, i.id, i.size, screen.name, Object.assign(i, { of, plan: [name, n] })), root.cleared(screen.name)));
    }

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
        running: root.still && root.glances && !root.asleep && root.desktopKeys.length > 0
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

    function refit(): void {
        if (!root.ready)
            return;
        const touched = root.items.filter(i => i.desktop && !i.desktop.plan).map(i => i.desktop.screen);
        const next = root.items.map(i => {
            const d = i.desktop;
            const desktop = d && Places.fitted(d, root.rooms[d.screen], root.roomsBefore[d.screen], room => touched.includes(d.screen) ? null : root.planned(d.plan, room));
            return desktop === d ? i : Object.assign({}, i, { desktop });
        });
        root.roomsBefore = Object.assign({}, root.roomsBefore, root.rooms);
        if (next.every((i, n) => i === root.items[n]))
            return;
        root.write(next);
    }

    function settledOn(screen: string): var {
        return !root.rooms[screen] ? root.items : root.items.map(i => i.desktop?.home && i.desktop.screen === screen ? Object.assign({}, i, { desktop: Places.settled(i.desktop, root.rooms[screen]) }) : i);
    }

    function joined(items: var, id: string, size: string, screen: string, at: var): var {
        const w = root.info(id);
        return w ? [...items, { key: `${id}-${Date.now().toString(36)}${items.length}`, id, size: w.sizes.includes(size) ? size : w.sizes[0], settings: at.settings ?? {}, board: false, of: at.of,
            desktop: { screen, x: at.x, y: at.y, dress: at.dress ?? "card", zoom: at.zoom ?? 1, order: root.above(items), room: root.rooms[screen], plan: at.plan } }] : items;
    }

    // On the desktop only: { x, y, dress, zoom, of }
    function addToDesktop(id: string, size: string, screen: string, at: var): string {
        const next = root.joined(root.items, id, size, screen, at);
        if (next === root.items)
            return "";
        root.keep(next);
        return next[next.length - 1].key;
    }

    function placeOf(key: string): var {
        return Places.shown(root.item(key)?.desktop, Quickshell.screens.map(s => s.name));
    }

    function stand(key: string, what: var): void {
        const d = root.item(key)?.desktop;
        const room = root.rooms[d?.screen];
        if (d && room)
            root.keep(root.changed(root.settledOn(d.screen), key, { desktop: Places.settled(Object.assign({}, d, what), room) }));
        else if (d)
            root.change(key, { desktop: Object.assign({}, d, { order: what.order ?? d.order, guest: Places.guest(Object.assign({}, root.placeOf(key), what)) }) });
    }

    function place(key: string, x: real, y: real): void {
        root.stand(key, { x: Math.round(x), y: Math.round(y), fixed: undefined, order: root.above(root.items) });
    }

    // dress ("card", "glass", "bare"), effect, zoom, fixed
    function wear(key: string, what: var): void {
        const d = root.item(key)?.desktop;
        if ("zoom" in what || ("fixed" in what && !root.rooms[d?.screen]))
            root.stand(key, what);
        else if (d)
            root.change(key, { desktop: Object.assign({}, d, what) });
    }

    function send(key: string, screen: string): void {
        const d = root.item(key)?.desktop;
        const room = root.rooms[screen];
        if (!d || !room)
            return;
        const there = Places.moved(Object.assign({}, d, { room: root.rooms[d.screen] ?? d.room }), room);
        root.keep(root.changed(root.settledOn(d.screen), key, { desktop: Places.settled(Object.assign(there, { screen, guest: undefined }), room) }));
    }

    // Version 1 kept "undefined" as the style of a layout chosen by hand, and nothing of it was seen
    function sound(items: var): var {
        return items.filter(i => i && i.key && i.id).map(i => i.of === "undefined" ? Object.assign({}, i, { of: undefined }) : i);
    }

    // All of them at once: another setup (services/setups.qml). What the widgets keep - alarms, tasks - stays
    function bring(items: var): void {
        root.arrange(false);
        root.keep(root.sound(items));
        root.refit();
    }

    function clearDesktop(screen: string): void {
        root.keep(root.cleared(screen));
    }

    function cleared(screen: string): var {
        return root.items.filter(i => i.board || i.desktop?.screen !== screen).map(i => i.desktop?.screen === screen ? Object.assign({}, i, { desktop: null }) : i);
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

    function spot(desktop: var, width: real, height: real, room: size): point {
        const at = Places.spot(desktop, width, height, room);
        return Qt.point(at.x, at.y);
    }

    // What all widgets of one kind share: alarms, tasks
    function store(id: string): var {
        return root.data[id] ?? ({});
    }

    function save(id: string, value: var): void {
        root.data = Object.assign({}, root.data, { [id]: value });
        kept.change({ data: root.data });
    }

    // --- Questions to widgets.py ---

    readonly property int mostKnown: 32
    property var known: ({}) // answers, by question

    function keepAnswer(name: string, said: var): void {
        delete root.known[name];
        root.known[name] = { at: Date.now(), said };
        for (const oldest of Object.keys(root.known).slice(0, -root.mostKnown))
            delete root.known[oldest];
    }

    function asksInternet(args: var): bool {
        return ["feed", "football", "github", "reviews"].includes(args[0]);
    }

    // Asks again only when the last good answer is older than `seconds`
    function ask(args: var, seconds: real, done: var): void {
        const name = args.join("\n");
        const old = root.known[name];
        if (root.asksInternet(args) && root.services?.internet?.may("widgets") === false) {
            done(old?.said ?? { ok: false, error: root.tr("Switched off in Settings, What asks the internet") });
            return;
        }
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
                    root.keepAnswer(proc.name, said);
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

    readonly property var firstItems: root.first.map(([id, size]) => ({ key: `${id}-1`, id, size, settings: {}, board: true, desktop: null }))

    Kept {
        id: kept

        name: "widgets"
        standards: ({ items: root.firstItems, data: {} })
        onRead: values => {
            root.items = root.sound(values.items);
            root.data = values.data;
        }
    }

    Component.onCompleted: {
        Kit.Kit.look = root.look;
        root.look.zoomed = Qt.binding(() => root.zoomed);
        root.reloadCatalog();
    }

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
