// SPDX-License-Identifier: GPL-3.0-or-later
// Setups: what the user arranged, kept together under a name - widgets, wallpaper, colours, pointer, taskbar.
// A style (theme) is how the desktop is built; a setup is how somebody lives in it. Each style wears one, and one may be worn by
// several. What is changed while a setup is worn is kept in it; going to another style or setup brings that one's things.
// The file: ~/.config/muda/setups.json { version, setups: [{ id, name, parts: [...], kept: { part: value } }], worn: { style: id }, begun: { style: true } }
// A new part: a name in `parts`, how it is now in now(), how it is put back in put().
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Scheme

Scope {
    id: root

    required property var services
    property string style: "default" // the one on the screen
    property var tr: text => text
    property var themes: () => [] // [{ name, label }]
    property string layout: "" // of the widgets, the style on the screen begins with: "desktopWidgets" in the tokens of its profile

    readonly property list<string> parts: ["widgets", "wallpaper", "colours", "pointer", "taskbar"]
    readonly property var partNames: ({ widgets: root.tr("Widgets"), wallpaper: root.tr("Wallpaper"), colours: root.tr("Colors"), pointer: root.tr("Pointer"), taskbar: root.tr("Taskbar") })
    // What belongs to this computer's screens and not to a setup
    readonly property list<string> ofThisPc: ["mainScreen", "hiddenScreens", "version"]

    property var list: []
    property var worn: ({})
    property var begun: ({}) // styles whose own widgets were laid out, or had no place
    readonly property string current: root.worn[root.style] ?? ""
    readonly property string picker: `file://${Quickshell.shellPath("profiles/SetupPicker.qml")}`

    // False from the moment a style or setup is left until the next one is on: what is seen in between belongs to neither
    property bool settled: false
    property bool readOnly: false // a file of a newer Muda, or a damaged one
    readonly property var engine: root.services.widgets?.engine ?? null
    readonly property var access: root.services.access
    readonly property bool plain: root.style === "default"

    function find(id: string): var {
        return root.list.find(s => s.id === id) ?? null;
    }

    function stylesOf(id: string): var {
        return Object.keys(root.worn).filter(s => root.worn[s] === id);
    }

    // --- How things are now, and how they are put back ---

    // The pictures that come with Muda move with every release: "" stands for the one of the style
    function ownPicture(path: string): string {
        return /\/(assets\/wallpapers|share\/caelestia)\/[^\/]*$/.test(path) ? "" : path;
    }

    function now(part: string): var {
        if (part === "widgets")
            return root.engine?.ready ? root.engine.items : undefined;
        if (part === "wallpaper") {
            const screens = {};
            for (const s in Wallpapers.screenWallpapers)
                screens[s] = Wallpapers.screenWallpapers[s];
            return Wallpapers.committed && Wallpapers.current !== "" ? { all: root.ownPicture(Wallpapers.current), screens } : undefined;
        }
        if (part === "colours") {
            const a = root.services.accent.entry;
            const accent = { accent: a.accent ?? "", automatic: a.automatic === true, bars: a.bars === true, frames: a.frames === true,
                surfaces: a.surfaces === true, tint: Number(a.tint) || 0, programs: a.programs !== false, glass: a.glass ?? {},
                scheme: a.scheme ?? "", ramps: a.ramps ?? {} };
            return root.plain ? { mode: Colours.mode === ColoursImpl.Light ? "light" : "dark", scheme: [Colours.scheme, Colours.flavour], accent } : { mode: root.services.profile.mode, accent };
        }
        if (part === "pointer")
            return root.access.pointers.length > 0 && !root.access.pointerBusy ? { theme: root.access.pointerChanged ? root.access.pointerTheme : "", size: root.access.pointerSize } : undefined;
        if (part === "taskbar")
            return root.shared(root.services.taskbar.stored);
        return undefined;
    }

    function shared(options: var): var {
        const out = {};
        for (const k in options)
            if (!root.ofThisPc.includes(k))
                out[k] = options[k];
        return out;
    }

    function put(part: string, value: var): void {
        if (part === "widgets") {
            root.engine?.bring(value);
        } else if (part === "wallpaper") {
            for (const s in Wallpapers.screenWallpapers)
                if (!value.screens?.[s])
                    Wallpapers.clearScreenWallpaper(s, false);
            for (const s in value.screens ?? {})
                Wallpapers.setWallpaperForScreen(s, value.screens[s], false);
            Wallpapers.setWallpaper(value.all || Wallpapers.stylePicture(), true);
        } else if (part === "colours") {
            if (root.plain) {
                root.services.accent.change(value.accent);
                if (value.scheme && !value.accent.accent && value.scheme.join() !== [Colours.scheme, Colours.flavour].join())
                    Colours.setScheme(value.scheme[0], value.scheme[1]);
                Colours.setMode(value.mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark);
            } else {
                root.services.profile.setMode(value.mode);
                root.services.accent.change(value.accent);
            }
        } else if (part === "pointer") {
            root.access.setPointer(value.theme, value.size);
        } else if (part === "taskbar") {
            const bar = root.services.taskbar, next = root.shared(value);
            for (const k of root.ofThisPc)
                if (k in bar.stored)
                    next[k] = bar.stored[k];
            bar.restore(next);
            bar.changed();
        }
    }

    // --- Wearing ---

    readonly property bool ready: (root.engine === null || root.engine.ready) && (root.access.pointers.length > 0 || root.patience === 0)
    property int patience: 12 // without an answer about pointers it goes on without them

    property bool dressed: false // the new style has its widgets, taskbar and colours

    onStyleChanged: root.leave()

    function leave(): void {
        root.settled = false;
        soon.stop();
        calm.stop(); // that of a change just before would keep the things of the old style as those of the new one
        arrive.interval = 1200; // the style itself, its pointer and its wallpaper come first
        arrive.restart();
        root.dressed = false;
        Qt.callLater(root.dress); // when the change is through
    }

    // What waits for nobody. The wallpaper and the pointer follow with `arrive`
    function dress(): void {
        if (root.dressed || !root.engine?.ready && arrive.running)
            return;
        const setup = root.find(root.current);
        if (setup)
            root.bring(setup, ["widgets", "taskbar", "colours"]);
        if (root.layout !== "" || !setup)
            root.beginWidgets();
        root.dressed = true;
    }

    Timer {
        id: arrive

        running: true
        interval: 1200
        onTriggered: {
            if (!root.ready || root.access.pointerBusy && root.patience > 0) {
                if (root.patience > 0)
                    root.patience -= 1;
                if (root.access.pointers.length === 0 && !root.access.pointerBusy)
                    root.access.load();
                arrive.interval = 500;
                arrive.restart();
                return;
            }
            root.dress();
            const setup = root.find(root.current);
            if (setup)
                root.bring(setup, ["wallpaper", "pointer"]);
            else if (!root.readOnly)
                root.first();
            calm.restart();
        }
    }

    // Pictures and pointers take a moment
    Timer {
        id: calm

        interval: 1800
        onTriggered: root.settled = !arrive.running // it starts this one anew
    }

    // Only what differs: at a normal start that is nothing
    function bring(setup: var, wanted: var): void {
        for (const part of setup.parts.filter(p => wanted.includes(p))) {
            const value = setup.kept[part];
            if (value === undefined || value === null)
                continue;
            const is = root.now(part);
            // "scheme" is known only to the default style
            const comparable = part === "colours" && !root.plain ? { mode: value.mode, accent: value.accent } : value;
            if (JSON.stringify(is) !== JSON.stringify(comparable))
                root.put(part, value);
        }
    }

    function onDesktop(items: var): string {
        return JSON.stringify((items ?? []).filter(i => i.desktop).map(i => [i.key, i.desktop]));
    }

    // Once for each style: its own widgets, where the desktop is empty or only came along from another setup. Those another style
    // brought by itself stay with it. What the person arranged is never touched
    function beginWidgets(): void {
        const engine = root.engine;
        if (!engine?.ready || root.readOnly || root.begun[root.style])
            return;
        root.begun = Object.assign({}, root.begun, { [root.style]: true });
        const here = root.onDesktop(engine.items);
        const strange = i => i.of && i.of !== root.style && i.desktop;
        const cameAlong = here === "[]" || root.list.some(s => s.id !== root.current && root.onDesktop(s.kept.widgets) === here);
        const alone = root.current === "" || root.stylesOf(root.current).length === 1;
        const gives = root.layout !== "" && cameAlong && alone;
        if (gives || engine.items.some(strange))
            engine.bring(engine.items.map(i => gives || strange(i) ? Object.assign({}, i, { desktop: null }) : i).filter(i => i.board || i.desktop));
        if (gives) {
            const main = root.services.system?.firstDisplay;
            engine.lay(root.layout, Quickshell.screens.find(s => s.name === main) ?? Quickshell.screens[0], root.style);
        }
        if (root.plain && Wallpapers.newcomer && root.onDesktop(engine.items) === "[]") {
            GlobalConfig.background.desktopClock.position = "top-left";
            GlobalConfig.background.desktopClock.enabled = true;
        }
        root.write();
    }

    // A style that is worn for the first time keeps things as they are, but for its own widgets
    function first(): void {
        root.beginWidgets();
        const label = root.themes().find(t => t.name === root.style)?.label ?? root.style;
        const setup = root.made(label.charAt(0).toUpperCase() + label.slice(1), root.parts);
        root.worn = Object.assign({}, root.worn, { [root.style]: setup.id });
        root.list = [...root.list, setup];
        root.write();
    }

    function made(name: string, parts: var): var {
        const kept = {};
        for (const part of root.parts) {
            const value = root.now(part);
            if (value !== undefined)
                kept[part] = value;
        }
        let id = Date.now().toString(36);
        while (root.find(id))
            id += "x";
        return { id, name: root.freeName(name), parts: [...parts], kept };
    }

    function freeName(name: string): string {
        const clean = name.trim().slice(0, 40) || root.tr("Setup");
        let out = clean;
        for (let n = 2; root.list.some(s => s.name === out); n++)
            out = `${clean} ${n}`;
        return out;
    }

    // --- What is changed is kept ---

    readonly property string seen: root.settled ? JSON.stringify(root.parts.map(p => root.now(p) ?? null)) : ""
    onSeenChanged: {
        if (root.settled)
            soon.restart();
    }

    Timer {
        id: soon

        interval: 500
        onTriggered: root.keep()
    }

    function keep(): void {
        const setup = root.find(root.current);
        if (!root.settled || !setup)
            return;
        const kept = Object.assign({}, setup.kept);
        for (const part of setup.parts) {
            const value = root.now(part);
            if (value !== undefined)
                kept[part] = part === "colours" ? Object.assign({}, kept.colours, value) : value;
        }
        if (JSON.stringify(kept) !== JSON.stringify(setup.kept))
            root.edit(setup.id, { kept });
    }

    // --- For the settings, the widget editor and the command line ---

    function edit(id: string, what: var): void {
        root.list = root.list.map(s => s.id === id ? Object.assign({}, s, what) : s);
        root.write();
    }

    // Another setup, for the style on the screen
    function wear(id: string): void {
        const setup = root.find(id);
        if (!setup || id === root.current)
            return;
        root.keep();
        root.settled = false;
        soon.stop();
        root.link(id, root.style);
        root.bring(root.find(id), root.parts);
        calm.restart();
    }

    function link(id: string, style: string): void {
        const setup = root.find(id);
        if (!setup || root.readOnly)
            return;
        if (style === root.style && id !== root.current && root.settled) {
            root.wear(id);
            return;
        }
        if ((setup.kept.widgets ?? []).some(i => i.of && i.of !== style))
            root.edit(id, { kept: Object.assign({}, setup.kept, { widgets: setup.kept.widgets.map(i => Object.assign({}, i, { of: undefined })) }) });
        root.worn = Object.assign({}, root.worn, { [style]: id });
        root.write();
    }

    // As things are now, worn from now on: change what you like, the old one stays as it was
    function create(name: string): string {
        if (root.readOnly || !root.settled)
            return "";
        root.keep();
        const setup = root.made(name || root.find(root.current)?.name || "", root.find(root.current)?.parts ?? root.parts);
        root.list = [...root.list, setup];
        root.worn = Object.assign({}, root.worn, { [root.style]: setup.id });
        root.write();
        return setup.id;
    }

    function rename(id: string, name: string): void {
        const setup = root.find(id);
        if (setup && name.trim() !== "" && name.trim() !== setup.name)
            root.edit(id, { name: root.freeName(name) });
    }

    // A part that is off is left alone: as it was before, whatever setup is worn
    function setPart(id: string, part: string, on: bool): void {
        const setup = root.find(id);
        if (!setup)
            return;
        root.edit(id, { parts: root.parts.filter(p => p === part ? on : setup.parts.includes(p)) });
        if (on && id === root.current)
            root.keep();
    }

    // Not the one on the screen. A style that wore it makes itself a new one
    function remove(id: string): void {
        if (id === root.current || root.readOnly)
            return;
        const worn = {};
        for (const s in root.worn)
            if (root.worn[s] !== id)
                worn[s] = root.worn[s];
        root.worn = worn;
        root.list = root.list.filter(s => s.id !== id);
        root.write();
    }

    function next(): string {
        if (root.settled && root.list.length > 1)
            root.wear(root.list[(root.list.findIndex(s => s.id === root.current) + 1) % root.list.length].id);
        return root.find(root.current)?.name ?? "";
    }

    // --- From another computer (moveIn.qml) ---

    // Beside those that are here. Gives what takeOut() needs to put it back, or null when nothing can be changed now
    function takeIn(list: var, worn: var): var {
        if (root.readOnly || !root.settled)
            return null;
        root.keep();
        const before = { worn: root.worn, brought: [] };
        const ids = {};
        for (const setup of list) {
            let id = `${Date.now().toString(36)}m${before.brought.length}`;
            while (root.find(id))
                id += "x";
            ids[setup.id] = id;
            before.brought.push(id);
            root.list = [...root.list, { id, name: root.freeName(setup.name), parts: [...setup.parts], kept: setup.kept }];
        }
        for (const style in worn)
            if (style !== root.style)
                root.worn = Object.assign({}, root.worn, { [style]: ids[worn[style]] });
        root.write();
        if (worn[root.style])
            root.wear(ids[worn[root.style]]);
        return before;
    }

    function takeOut(before: var): void {
        const back = {};
        for (const style in root.worn)
            back[style] = before.brought.includes(root.worn[style]) ? before.worn[style] : root.worn[style];
        if (back[root.style] !== root.current && root.find(back[root.style]))
            root.wear(back[root.style]);
        for (const style in back)
            if (!root.find(back[style]))
                delete back[style];
        root.worn = back;
        root.list = root.list.filter(s => !before.brought.includes(s.id) || s.id === root.current);
        root.write();
    }

    // --- File ---

    function write(): void {
        if (!root.readOnly)
            file.setText(JSON.stringify({ version: 1, setups: root.list, worn: root.worn, begun: root.begun }, null, 1));
    }

    FileView {
        id: file

        path: `${Quickshell.env("MUDA_USER_DIR") || (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/muda"}/setups.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    Component.onCompleted: {
        const text = file.text();
        if (!text)
            return;
        try {
            const kept = JSON.parse(text);
            root.readOnly = Number(kept.version) > 1;
            root.list = kept.setups.filter(s => s && s.id && s.name && s.kept && Array.isArray(s.parts));
            root.worn = kept.worn ?? {};
            root.begun = kept.begun ?? {};
        } catch (e) {
            root.readOnly = true;
            console.warn("[setups] setups.json is damaged: nothing is changed in it. Mend it or take it away");
        }
    }
}
