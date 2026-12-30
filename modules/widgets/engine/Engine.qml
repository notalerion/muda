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
    // Backup power: nothing on the desktop moves or asks
    property bool still: false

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
    readonly property var desktopKeys: root.items.filter(i => i.desktop && root.info(i.id)).sort((a, b) => (a.desktop.order ?? 0) - (b.desktop.order ?? 0)).map(i => i.key)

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
        root.change(key, { desktop: { screen, x: 760 + others % 3 * 312, y: 80 + Math.floor(others / 3) * 158, order: root.above() } });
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

    // On the desktop only: { x, y, dress, zoom }
    function addToDesktop(id: string, size: string, screen: string, at: var): string {
        const w = root.info(id);
        if (!w)
            return "";
        const key = `${id}-${Date.now().toString(36)}${root.items.length}`;
        root.items = [...root.items, { key, id, size: w.sizes.includes(size) ? size : w.sizes[0], settings: at.settings ?? {}, board: false,
            desktop: { screen, x: at.x, y: at.y, dress: at.dress ?? "card", zoom: at.zoom ?? 1, order: root.above() } }];
        root.write();
        return key;
    }

    // dress ("card", "glass", "bare"), zoom, screen
    function wear(key: string, what: var): void {
        const i = root.item(key);
        if (i?.desktop)
            root.change(key, { desktop: Object.assign({}, i.desktop, what) });
    }

    // All of them at once: another setup (services/setups.qml). What the widgets keep - alarms, tasks - stays
    function bring(items: var): void {
        root.arrange(false);
        root.items = items.filter(i => i && i.key && i.id);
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
        if (i?.desktop)
            root.change(key, { desktop: Object.assign({}, i.desktop, { x: Math.round(x), y: Math.round(y), fixed: undefined, order: root.above() }) });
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
            root.items = kept.items.filter(i => i && i.key && i.id);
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
