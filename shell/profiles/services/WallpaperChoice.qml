// SPDX-License-Identifier: GPL-3.0-or-later
// One open list of wallpapers: what it shows, the chosen one, trying it on and taking it back, keys. A style draws it.
// Each screen can have its own open, so it is handed out: services.wallpaper.choice.createObject(owner).
// Same file in shell/profiles/services and prototype/profiles/services.
// New: looked at switcher.qml, which stands once for all screens; two of these can be open at the same time.
import QtQuick
import Quickshell

QtObject {
    id: root

    required property var wallpaper

    property bool open: false
    property string screenName: ""
    property bool onlyHere: false
    property string query: ""
    property string group: ""
    property string shape: ""
    property int index: 0
    property bool tried: false

    readonly property var screen: Quickshell.screens.find(s => s.name === root.screenName) ?? null
    readonly property bool upright: root.screen !== null && root.screen.height > root.screen.width
    readonly property string target: root.onlyHere ? root.screenName : ""
    readonly property string live: root.open ? root.wallpaper.forScreen(root.screenName) : ""
    readonly property bool hasOwn: root.open && root.wallpaper.screenWallpapers !== null && root.wallpaper.hasScreenOverride(root.screenName)
    readonly property var groups: root.open ? root.wallpaper.groups : []
    readonly property var found: root.open ? root.wallpaper.find(root.query, root.group, root.shape) : []
    readonly property bool narrowed: root.query.trim() !== "" || root.group !== "" || root.shape !== ""
    readonly property var entries: root.found.length > 0 || root.narrowed || root.live === "" ? root.found : [root.entryOf(root.live)]
    readonly property var current: root.entries[Math.max(0, Math.min(root.entries.length - 1, root.index))] ?? null

    signal stepped
    signal done

    onUprightChanged: {
        if (root.open && root.upright && !root.tried)
            root.onlyHere = true;
    }
    onQueryChanged: root.index = 0
    onGroupChanged: root.index = 0
    onShapeChanged: root.index = 0
    Component.onDestruction: root.end()

    function entryOf(path: string): var {
        const name = path.slice(path.lastIndexOf("/") + 1);
        return { id: path, path, name, baseName: name.replace(/\.[^.]+$/, "") || name, category: "", orientation: root.upright ? "portrait" : "landscape", isImage: true };
    }

    function begin(screenName: string): void {
        root.screenName = screenName;
        root.query = root.group = root.shape = "";
        root.tried = false;
        root.open = true;
        root.onlyHere = root.hasOwn || root.upright;
        root.index = Math.max(0, root.entries.findIndex(e => e.path === root.live));
    }

    function end(): void {
        if (root.tried)
            root.wallpaper?.reset();
        root.tried = false;
        root.open = false;
    }

    function rows(columns: int): var {
        const rows = [];
        for (let i = 0; i < root.entries.length; i += columns)
            rows.push({ id: `row:${i}`, items: root.entries.slice(i, i + columns).map((e, j) => Object.assign({}, e, { flatIdx: i + j })) });
        return rows;
    }

    function choose(index: int): void {
        if (root.entries.length === 0)
            return;
        root.index = Math.max(0, Math.min(root.entries.length - 1, index));
        root.tried = true;
        root.wallpaper.setWallpaper(root.current.path, root.target, false);
        root.stepped();
    }

    function click(index: int): void {
        if (index === root.index)
            root.take();
        else
            root.choose(index);
    }

    function random(): void {
        const all = root.entries.filter(e => !e.offered);
        const tall = root.upright && root.onlyHere ? all.filter(e => e.orientation === "portrait") : [];
        const from = tall.length > 0 ? tall : all;
        if (from.length > 0)
            root.choose(root.entries.indexOf(from[Math.floor(Math.random() * from.length)]));
    }

    function take(): void {
        if (root.current)
            root.wallpaper.setWallpaper(root.current.path, root.target, true);
        else
            root.wallpaper.commit();
        root.tried = false;
        root.done();
    }

    function back(): void {
        root.end();
        root.done();
    }

    function adjust(): void {
        root.take();
        root.wallpaper.adjust();
    }

    function dropOwn(): void {
        root.wallpaper.clearScreen(root.screenName, true);
        root.onlyHere = false;
        root.tried = false;
    }

    function press(key: int, columns: int, cursorAtStart: bool, cursorAtEnd: bool): bool {
        switch (key) {
        case Qt.Key_Escape:
            root.back();
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.take();
            return true;
        case Qt.Key_Down:
            root.choose(root.index + columns);
            return true;
        case Qt.Key_Up:
            root.choose(root.index - columns);
            return true;
        case Qt.Key_Right:
            if (cursorAtEnd)
                root.choose(root.index + 1);
            return cursorAtEnd;
        case Qt.Key_Left:
            if (cursorAtStart)
                root.choose(root.index - 1);
            return cursorAtStart;
        case Qt.Key_Tab:
            root.onlyHere = !root.onlyHere;
            return true;
        }
        return false;
    }
}
