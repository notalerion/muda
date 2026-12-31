// SPDX-License-Identifier: GPL-3.0-or-later
// Setups: what the user arranged, kept together under a name - widgets, wallpaper, colours, pointer, taskbar.
// A style (theme) is how the desktop is built; a setup is how somebody lives in it. Each style wears one, and one may be worn by
// several. What is changed while a setup is worn is kept in it; going to another style or setup brings that one's things.
// The file: ~/.config/muda/setups.json { version, setups: [{ id, name, parts: [...], kept: { part: value } }], worn: { style: id }, begun: { style: true } }
// A new part is one entry in `parts`.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    required property var services
    property string style: "default" // the one on the screen
    property var themes: () => [] // [{ name, label }]
    property string layout: "" // of the widgets, the style on the screen begins with: "desktopWidgets" in the tokens of its profile

    // key: its name in the file. now(): undefined while it cannot be told. own: each style has its own on the screen.
    // late: follows when the style is there. comparable(value): the kept value as now() would say it here.
    // joins: now() may leave out what was kept. missing(value, tell): names what was kept and is not on this computer any more
    readonly property var parts: [
        {
            key: "widgets", name: Tr.tr("Widgets"), own: true,
            now: () => root.engine?.ready ? root.engine.items : undefined,
            put: value => root.engine?.bring(value),
            missing: (value, tell) => [...new Set(value.map(i => i.id))].filter(id => !root.engine?.info(id)).forEach(tell)
        },
        {
            key: "wallpaper", name: Tr.tr("Wallpaper"), late: true,
            now: () => Wallpapers.committed && Wallpapers.current !== "" ? { all: root.ownPicture(Wallpapers.current), screens: Object.assign({}, Wallpapers.screenWallpapers) } : undefined,
            put: value => {
                for (const s in Wallpapers.screenWallpapers)
                    if (!value.screens?.[s])
                        Wallpapers.clearScreenWallpaper(s, false);
                for (const s in value.screens ?? {})
                    Wallpapers.setWallpaperForScreen(s, value.screens[s], false);
                Wallpapers.setWallpaper(value.all || Wallpapers.stylePicture(), true);
            },
            missing: (value, tell) => [...new Set([value.all, ...Object.values(value.screens ?? {})])].filter(Boolean).forEach(path => there.call(["-e", path], said => {
                if (!said.ok)
                    tell(path.split("/").pop());
            }, null))
        },
        {
            key: "colours", name: Tr.tr("Colors"), joins: true,
            now: root.coloursNow,
            put: root.putColours,
            // "scheme" is known only to the default style
            comparable: value => root.plain ? value : { mode: value.mode, accent: value.accent }
        },
        {
            key: "pointer", name: Tr.tr("Pointer"), late: true,
            now: () => root.access.pointers.length > 0 && !root.access.pointerBusy ? { theme: root.access.pointerChanged ? root.access.pointerTheme : "", size: root.access.pointerSize } : undefined,
            put: value => root.access.setPointer(value.theme, value.size),
            missing: (value, tell) => {
                if (value.theme && root.access.pointers.length > 0 && !root.access.pointers.some(p => p.id === value.theme && p.here))
                    tell(value.theme);
            }
        },
        {
            key: "taskbar", name: Tr.tr("Taskbar"), own: true,
            now: () => root.shared(root.services.taskbar.stored),
            put: value => {
                const bar = root.services.taskbar, next = root.shared(value);
                for (const k of root.ofThisPc)
                    if (k in bar.stored)
                        next[k] = bar.stored[k];
                bar.restore(next);
            }
        }
    ]
    // What belongs to this computer's screens and not to a setup
    readonly property list<string> ofThisPc: ["mainScreen", "hiddenScreens", "version"]

    property var list: []
    property var worn: ({})
    property var begun: ({}) // styles whose own widgets were laid out, or had no place
    readonly property string current: root.worn[root.style] ?? ""
    readonly property string picker: `file://${Quickshell.shellPath("profiles/SetupPicker.qml")}`

    // False from the moment a style or setup is left until the next one is on: what is seen in between belongs to neither
    property bool settled: false
    readonly property alias readOnly: kept.readOnly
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

    function coloursNow(): var {
        const a = root.services.accent.entry;
        const accent = { accent: a.accent ?? "", automatic: a.automatic === true, bars: a.bars === true, frames: a.frames === true,
            surfaces: a.surfaces === true, tint: Number(a.tint) || 0, programs: a.programs !== false, glass: a.glass ?? {},
            scheme: a.scheme ?? "", ramps: a.ramps ?? {} };
        return root.plain ? { mode: Colours.mode === ColoursImpl.Light ? "light" : "dark", scheme: [Colours.scheme, Colours.flavour], accent } : { mode: root.services.profile.mode, accent };
    }

    function putColours(value: var): void {
        if (!root.plain) {
            root.services.profile.setMode(value.mode);
            root.services.accent.change(value.accent);
            return;
        }
        root.services.accent.change(value.accent);
        if (value.scheme && !value.accent.accent && value.scheme.join() !== [Colours.scheme, Colours.flavour].join())
            Colours.setScheme(value.scheme[0], value.scheme[1]);
        Colours.setMode(value.mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark);
    }

    function shared(options: var): var {
        const out = {};
        for (const k in options)
            if (!root.ofThisPc.includes(k))
                out[k] = options[k];
        return out;
    }

    // --- Wearing ---

    readonly property bool ready: (root.engine === null || root.engine.ready) && (root.access.pointers.length > 0 || root.patience === 0)
    property int patience: 12 // without an answer about pointers it goes on without them

    property string dressed: "" // the style that has its widgets, taskbar and colours on the screen

    onStyleChanged: {
        root.keepIn(root.worn[root.dressed] ?? "", root.parts.filter(p => p.own));
        root.leave();
    }

    function leave(): void {
        root.settled = false;
        root.broughtBack = [];
        calm.stop(); // that of a change just before would keep the things of the old style as those of the new one
        arrive.interval = 1200; // the style itself, its pointer and its wallpaper come first
        arrive.restart();
        root.dressed = "";
        Qt.callLater(root.dress); // when the change is through
    }

    // What waits for nobody. The wallpaper and the pointer follow with `arrive`
    function dress(): void {
        if (root.dressed !== "" || !root.engine?.ready && arrive.running)
            return;
        const setup = root.find(root.current);
        if (setup)
            root.bring(setup, root.parts.filter(p => !p.late));
        if (root.layout !== "" || !setup)
            root.beginWidgets();
        root.dressed = root.style;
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
                root.bring(setup, root.parts.filter(p => p.late));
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
        for (const part of wanted.filter(p => setup.parts.includes(p.key))) {
            const value = setup.kept[part.key];
            if (value === undefined || value === null)
                continue;
            if (JSON.stringify(part.now()) === JSON.stringify(part.comparable ? part.comparable(value) : value))
                continue;
            part.put(value);
            root.broughtBack = [...root.broughtBack, { part, value }];
        }
    }

    // --- What could not be put back is said, once for each thing ---

    property var broughtBack: []
    property list<string> told: []
    readonly property bool through: root.settled && !root.access.pointerBusy
    onThroughChanged: {
        const setup = root.find(root.current), brought = root.broughtBack;
        if (!root.through || !setup)
            return;
        root.broughtBack = [];
        for (const { part, value } of brought)
            part.missing?.(value, what => root.tellMissing(setup, part.name, what));
    }

    function tellMissing(setup: var, part: string, what: string): void {
        const about = [setup.id, part, what].join("\n");
        if (root.told.includes(about))
            return;
        root.told = [...root.told, about];
        notices.tell(Tr.tr("Not everything of %1 is back").arg(setup.name), Tr.tr("%1: %2 is not on this computer any more.").arg(part).arg(what), "dialog-warning");
    }

    Notices {
        id: notices

        app: Tr.tr("Setups")
    }

    HelperProcess {
        id: there

        script: "test"
        text: true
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
        const setup = root.made(label.charAt(0).toUpperCase() + label.slice(1), root.parts.map(p => p.key));
        root.worn = Object.assign({}, root.worn, { [root.style]: setup.id });
        root.list = [...root.list, setup];
        root.write();
    }

    function made(name: string, parts: var): var {
        const kept = {};
        for (const part of root.parts) {
            const value = part.now();
            if (value !== undefined)
                kept[part.key] = value;
        }
        let id = Date.now().toString(36);
        while (root.find(id))
            id += "x";
        return { id, name: root.freeName(name), parts: [...parts], kept };
    }

    function freeName(name: string): string {
        const clean = name.trim().slice(0, 40) || Tr.tr("Setup");
        let out = clean;
        for (let n = 2; root.list.some(s => s.name === out); n++)
            out = `${clean} ${n}`;
        return out;
    }

    // --- What is changed is kept ---

    readonly property string seen: root.settled ? JSON.stringify(root.parts.map(p => p.now() ?? null)) : ""
    onSeenChanged: {
        if (root.settled)
            Qt.callLater(root.keep);
    }

    function keep(): void {
        root.keepIn(root.current, root.settled ? root.parts : root.dressed !== "" ? root.parts.filter(p => p.own) : []);
    }

    function keepIn(id: string, wanted: var): void {
        const setup = root.find(id);
        if (!setup)
            return;
        const kept = Object.assign({}, setup.kept);
        for (const part of wanted.filter(p => setup.parts.includes(p.key))) {
            const value = part.now();
            if (value !== undefined)
                kept[part.key] = part.joins ? Object.assign({}, kept[part.key], value) : value;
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
        root.broughtBack = [];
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
        const setup = root.made(name || root.find(root.current)?.name || "", root.find(root.current)?.parts ?? root.parts.map(p => p.key));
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
        root.edit(id, { parts: [...setup.parts.filter(p => p !== part), ...(on ? [part] : [])] });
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
        kept.change({ version: 1, setups: root.list, worn: root.worn, begun: root.begun });
    }

    Kept {
        id: kept

        name: "setups"
        folder: Paths.own
        standards: ({ setups: [], worn: {}, begun: {} })
        onRead: values => {
            root.list = values.setups.filter(s => s && s.id && s.name && s.kept && Array.isArray(s.parts));
            root.worn = values.worn;
            root.begun = values.begun;
        }
    }

    Component.onCompleted: kept.waitForJob()
}
