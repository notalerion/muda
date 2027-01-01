// SPDX-License-Identifier: GPL-3.0-or-later
// What the user chose for the taskbar (Settings > Personalization > Taskbar), for every style.
import QtQuick
import Quickshell
import Caelestia.Services
import qs.services
import qs.utils
import "buttons.js" as Buttons

QtObject {
    id: root

    // Only what differs from the defaults below
    readonly property var stored: root.kept.values
    // The order of the buttons after dragging, for this session. The pinned apps keep theirs on disk
    property var order: []

    // What the style on screen begins with where it differs from the table: "taskbar" in the tokens of its profile
    property var usual: ({})

    // The one table: a key that is not here does not exist, a value that does not fit gives the default
    readonly property var defaults: {
        const all = {
            alignment: "center",
            search: false, // you search by typing in Start
            start: true,
            taskView: true,
            widgets: true,
            weather: true, // temperature and words beside the widgets picture
            clipboard: true, // the clipboard button, in every style
            system: true,
            bell: true,
            programs: false, // the programs that run, in a bar that has no buttons for them of its own
            corner: true,
            locked: false, // buttons cannot be dragged
            startPicture: "windows",
            startFile: "",
            startAll: "category", // how Start shows all programs
            leftOrder: ["start", "search", "taskView", "apps"],
            rightOrder: ["widgets", "tray", "clipboard", "system", "clock"],

            allScreens: true,
            hiddenScreens: [],
            appsOn: "main", // "all", "main" (and where the window is open) or "open"
            mainScreen: "",
            place: "bottom",
            barAt: "left", // of a bar that can stand upright
            deck: ["clock", "weather", "perf", "net", "media"], // the parts of the panel at the lower edge, where the style has it
            deckHover: true,
            wallLook: "color",
            wallPitch: 10,
            wallBright: 85,
            autoHide: false,
            autoHideMaximised: false,

            shape: "full",
            height: "normal",
            iconSize: 24,
            spacing: 0,
            radius: 8,
            margin: 8,
            line: true,

            combine: "always", // "full" or "never"
            combineOther: "always",
            badges: true,
            plate: true, // the square behind programs
            plateStrength: 100,
            plateSystem: false, // behind Start, Search and Task View
            indicator: "normal",
            indicatorColor: "", // "": the accent colour
            previews: true,
            previewDelay: 400,
            wheel: "none",
            middleClick: "new",

            seconds: false,
            weekday: false,
            hours12: "region",
            clockLines: "two",
            dateForm: "short",
            secondZone: ""
        };
        // Per state a look with its colour and strength. "same": the one of the desktop
        for (const s of root.states) {
            all[`look.${s}`] = s === "desktop" ? "normal" : "same";
            all[`color.${s}`] = "#000000";
            all[`strength.${s}`] = 40;
        }
        for (const [key, value] of Object.entries(root.usual)) {
            if (key in all)
                all[key] = value;
        }
        return all;
    }
    // From weak to strong: the last one that holds decides
    readonly property var states: ["desktop", "window", "maximised", "start", "taskView", "saver"]
    readonly property var choices: ({
            alignment: ["center", "left"],
            appsOn: ["all", "main", "open"],
            wallLook: ["dots", "vivid", "mono", "color"],
            place: ["bottom", "top"],
            barAt: ["left", "top"],
            shape: ["full", "floating", "islands"],
            height: ["small", "normal", "large"],
            combine: ["always", "full", "never"],
            combineOther: ["always", "full", "never"],
            indicator: ["normal", "wide", "dot", "none"],
            wheel: ["none", "volume", "desktops", "windows"],
            middleClick: ["new", "close", "none"],
            startPicture: ["windows", "dots", "apps", "file"],
            startAll: ["category", "grid", "list"],
            clockLines: ["two", "one"],
            hours12: ["region", true, false],
            dateForm: ["short", "long", "iso", "none"],
            look: ["same", "normal", "clear", "tint", "blur", "acrylic", "opaque"]
        })
    readonly property var ranges: ({
            wallPitch: [4, 32],
            wallBright: [10, 100],
            iconSize: [16, 40],
            spacing: [0, 16],
            radius: [0, 32],
            margin: [0, 24],
            plateStrength: [0, 300],
            previewDelay: [0, 2000],
            strength: [0, 100]
        })
    readonly property var groups: ({
            look: ["line"].concat(...root.states.map(s => [`look.${s}`, `color.${s}`, `strength.${s}`])),
            shape: ["shape", "barAt", "height", "iconSize", "spacing", "radius", "margin"],
            place: ["place", "alignment", "allScreens", "hiddenScreens", "appsOn", "mainScreen", "autoHide", "autoHideMaximised"],
            parts: ["search", "start", "taskView", "widgets", "weather", "clipboard", "system", "bell", "corner", "programs", "startPicture", "startFile", "startAll", "leftOrder", "rightOrder"],
            buttons: ["locked", "combine", "combineOther", "badges", "plate", "plateStrength", "plateSystem", "indicator", "indicatorColor", "previews", "previewDelay", "wheel", "middleClick"],
            deck: ["deck", "deckHover"],
            wall: ["wallLook", "wallPitch", "wallBright"],
            clock: ["seconds", "weekday", "hours12", "clockLines", "dateForm", "secondZone"]
        })

    // From Services.qml
    property var clock: null
    property var zoneNames: ({})
    property var wm: null
    property var wallpaper: null
    property var apps: null
    property var multitasking: null
    property var notifications: null
    property var files: null
    property var sound: null

    // The service that knows the main screen (displays.qml). The tray and all apps are there
    property var displays: null
    readonly property string mainScreen: root.displays?.main ?? Quickshell.screens[0]?.name ?? ""

    // Chosen here, by a setup or by a known place; not when the file is read
    signal changed

    // The options stood here until there was taskbar.json, which always names its version: they are taken over once
    required property Kept former

    readonly property Kept kept: Kept {
        id: kept

        name: "taskbar"
        folder: Paths.state
        onRead: values => {
            if ("version" in values)
                return;
            root.former.waitForJob();
            if (root.former.stored?.taskbar)
                kept.put(Object.assign({ version: 1 }, root.former.stored.taskbar));
        }
    }

    function fits(key: string, value: var): bool {
        const usual = root.defaults[key];
        if (key === "hours12")
            return root.choices.hours12.includes(value);
        if (usual === undefined || typeof value !== typeof usual || Array.isArray(value) !== Array.isArray(usual))
            return false;
        const kind = key.split(".")[0];
        if (Array.isArray(usual)) {
            if (!value.every(v => typeof v === "string"))
                return false;
            // An order names every part once
            return !key.endsWith("Order") || [...value].sort().join() === [...usual].sort().join();
        }
        if (root.choices[kind])
            return root.choices[kind].includes(value) && !(key === "look.desktop" && value === "same");
        if (root.ranges[kind])
            return value >= root.ranges[kind][0] && value <= root.ranges[kind][1];
        if (kind === "color" || kind === "indicatorColor")
            return /^#[0-9a-f]{6}$/i.test(value) || value === usual;
        if (key === "startFile")
            return value === "" || value.startsWith("/");
        if (key === "secondZone")
            return /^[A-Za-z0-9_+\/-]*$/.test(value);
        return true;
    }

    function get(key: string): var {
        const value = root.stored[key];
        return root.fits(key, value) ? value : root.defaults[key];
    }

    function set(key: string, value: var): void {
        if (!root.fits(key, value))
            return;
        const next = Object.assign({}, root.stored);
        if (JSON.stringify(value) === JSON.stringify(root.defaults[key]))
            delete next[key];
        else
            next[key] = value;
        root.restore(next);
    }

    // One value for several states: "look" for ["desktop", "window"]
    function setFor(kind: string, states: var, value: var): void {
        const next = Object.assign({}, root.stored);
        for (const s of states) {
            const key = `${kind}.${s}`;
            if (root.fits(key, value))
                next[key] = value;
            if (next[key] === root.defaults[key])
                delete next[key];
        }
        root.restore(next);
    }

    function showsOn(screenName: string): bool {
        return !root.get("hiddenScreens").includes(screenName);
    }

    function setShownOn(screenName: string, on: bool): void {
        const others = root.get("hiddenScreens").filter(n => n !== screenName);
        root.set("hiddenScreens", on ? others : [...others, screenName]);
    }

    function isOnlyOn(screenName: string): bool {
        return root.showsOn(screenName) && !Quickshell.screens.some(s => s.name !== screenName && root.showsOn(s.name));
    }

    function screenText(screen: var): string {
        return screen.model ? `${screen.model} (${screen.name})` : screen.name;
    }

    function touched(group: string): bool {
        return root.groups[group].some(k => k in root.stored);
    }

    function reset(group: string): void {
        const next = Object.assign({}, root.stored);
        for (const key of root.groups[group])
            delete next[key];
        root.restore(next);
    }

    function restore(value: var): void {
        root.kept.put(Object.assign({ version: 1 }, Array.isArray(value) ? {} : value));
        root.changed();
    }

    // --- What the bars share -------------------------------------------------------------------

    function windowsOn(screenName: string): var {
        const desk = root.wm?.activeWorkspaceFor?.(screenName);
        return (root.wm?.toplevels ?? []).filter(t => t && !t.isMinimized && t.monitor === screenName && (desk === undefined || t.workspaceId === desk));
    }

    // "Program · title" of the window in use on this screen, else of one that is seen there
    function titleOn(screenName: string): string {
        const open = (root.wm?.toplevels ?? []).filter(w => !w.isMinimized);
        const desk = root.wm?.activeWorkspaceFor(screenName);
        const shown = open.find(w => w.activated && (!w.monitor || w.monitor === screenName)) ?? open.find(w => w.workspaceId === desk);
        if (!shown)
            return "";
        const title = shown.title.trim();
        const program = shown.appId ? root.programOf(shown.appId, true).name : "";
        return program && title && title.toLowerCase() !== program.toLowerCase() ? `${program} · ${title}` : title || program;
    }

    // A minimised window has left its desktop: it stays in the bar, the way back to it
    function isListed(w: var): bool {
        return root.multitasking?.get("taskbarWindows") !== "current" || w.isMinimized
            || w.workspaceId === (root.wm?.activeWorkspaceFor?.(w.monitor) ?? w.workspaceId);
    }

    // --- The buttons of the programs: { key, group, appId, name, icon, names, label, pinned, windows, active, minimized, starting } ---

    // Asked once for each window class, until a name or a picture changes
    readonly property var known: {
        const _ = root.apps?.identityRevision;
        return { entries: Buttons.table((root.apps?.entries ?? []).filter(e => e?.id), e => String(e.id).toLowerCase()), programs: {} };
    }
    // The buttons made last for each bar: one with nothing new stays the same object, so only the others are drawn again
    readonly property var made: ({})

    // keep: a window class or a pin, not a title
    function programOf(name: string, keep: bool): var {
        const own = name.trim();
        const before = root.known.programs[own];
        if (before)
            return before;
        const id = root.known.entries[own.toLowerCase()] ? own : root.apps.desktopId(own) || own;
        const entry = root.known.entries[id.toLowerCase()];
        const appId = String(entry?.id ?? id);
        const ident = root.apps.identity(appId);
        const title = ident.overridden && ident.name || entry?.name || Buttons.titled(own);
        const names = [appId, appId.split(".").pop(), title, ident.origName].map(n => n.toLowerCase());
        const program = { key: id.toLowerCase(), appId: appId, name: title, icon: root.apps.iconFor(own), names: names.filter((n, i) => n && names.indexOf(n) === i) };
        if (keep)
            root.known.programs[own] = program;
        return program;
    }

    function asBefore(bar: string, buttons: var): var {
        const before = root.made[bar] ?? { list: [], byKey: {} };
        const list = buttons.map(b => before.byKey[b.key] && Buttons.same(before.byKey[b.key], b) ? before.byKey[b.key] : b);
        if (list.length === before.list.length && list.every((b, i) => b === before.list[i]))
            return before.list;
        root.made[bar] = { list: list, byKey: Buttons.table(list, b => b.key) };
        return list;
    }

    function startingOn(screenName: string, everywhere: bool): var {
        return Starting.shown.filter(s => everywhere || s.screen === screenName).map(s => s.id);
    }

    // With one taskbar there is nothing to divide
    readonly property string spread: Quickshell.screens.length > 1 && root.get("allScreens") ? root.get("appsOn") : "all"

    // One button for each program, the pinned ones too. main: the bar of the main screen
    function buttonsOn(screenName: string, main: bool): var {
        const all = root.spread === "all";
        const windows = (root.wm?.toplevels ?? []).filter(t => (all || main && (root.spread === "main" || !t.monitor) || t.monitor === screenName) && root.isListed(t));
        return root.asBefore(`${screenName}/programs`, Buttons.groups(windows, all || main ? root.apps.pinnedBar : [], root.order, root.programOf, root.startingOn(screenName, all || main)));
    }

    // The same with one button for each window, and its title
    function windowButtonsOn(screenName: string, programs: var): var {
        return root.asBefore(`${screenName}/windows`, Buttons.separate(programs, w => root.apps.formatTitle(w.appId, w.title)));
    }

    // Only the programs that run on this screen, in the order they came
    function programsOn(screenName: string): var {
        return root.asBefore(`${screenName}/running`, Buttons.groups((root.wm?.toplevels ?? []).filter(t => t.monitor === screenName && root.isListed(t)), [], [], root.programOf, root.startingOn(screenName, false)));
    }

    // Programs that only another screen shows keep their place
    function orderButtons(groups: var): void {
        const keys = groups.filter((k, i) => groups.indexOf(k) === i);
        root.order = keys.concat(root.order.filter(k => !keys.includes(k)));
        const pins = root.apps.pinnedBar;
        const sorted = Buttons.ranked([...pins], p => root.programOf(p, true).key, keys);
        if (sorted.join("\n") !== pins.join("\n"))
            root.apps.setBarPins(sorted);
    }

    // false: it has several windows, the bar lets one choose. another: one more window
    function pressButton(button: var, another: bool): bool {
        if (!another && button.windows.length > 1)
            return false;
        if (!another && button.windows.length === 1)
            root.wm.pressWindow(button.windows[0].address);
        else
            root.apps.launch(button.appId, another);
        return true;
    }

    function middlePress(button: var): void {
        const what = root.get("middleClick");
        if (what === "new")
            root.apps.launch(button.appId, true);
        else if (what === "close" && button.windows.length === 1)
            root.wm.closeWindow(button.windows[0].address);
    }

    function closeButton(button: var): void {
        button.windows.forEach(w => root.wm.closeWindow(w.address));
    }

    // What the programs say themselves, by the key of their button
    readonly property LauncherEntries heard: Copies.programs
    readonly property var told: {
        const _ = root.apps?.identityRevision;
        return Object.entries(root.heard.entries).reduce((all, [id, said]) => {
            const program = root.apps?.desktopId(id).toLowerCase() ?? "";
            return program === "" ? all : Object.assign(all, { [program]: said });
        }, {});
    }

    // 0 to 1, or -1: it is at nothing
    function howFar(button: var): real {
        return root.told[button.group]?.progress ?? -1;
    }

    function hasFailed(button: var): bool {
        return root.howFar(button) >= 0 && root.told[button.group].urgent;
    }

    // One of its windows came while one typed in another, and got no keys
    function waitsFor(button: var): bool {
        return button?.windows.some(w => w.waits) ?? false;
    }

    // "": it plays nothing, or nobody can tell; "on", "muted": the same mute as in the mixer
    function soundOf(button: var): string {
        return root.sound?.stateOf(button?.windows ?? []) ?? "";
    }

    function toggleSound(button: var): void {
        root.sound?.toggle(button?.windows ?? []);
    }

    // Its own number before that of its notices: it knows what was read elsewhere
    function unreadOf(button: var): int {
        if (!root.get("badges") || Notifs.quiet)
            return 0;
        const own = root.told[button.group]?.count ?? -1;
        return own >= 0 ? own : root.notifications?.countFor(button.names) ?? 0;
    }

    // What this program opened last: [{ text, picture, run }]
    function recentOf(button: var): var {
        const names = [...button.names, ...button.windows.map(w => w.appId.toLowerCase())];
        return (root.files?.recent ?? []).filter(f => (f.apps ?? []).some(a => names.includes(a))).slice(0, 10).map(f => ({
            text: String(f.name),
            picture: root.apps.iconForAny([String(f.mime ?? "").replace("/", "-"), `${String(f.mime ?? "").split("/")[0]}-x-generic`, "text-x-generic"]),
            run: () => root.apps.openWith(button.appId, f.path)
        }));
    }

    // A press on a program: its window, or the one after that in use
    function openProgram(program: var): void {
        const all = program?.windows ?? [];
        root.openWindow(all[(all.findIndex(w => w.activated) + 1) % all.length]);
    }

    function bringWindow(w: var): void {
        if (w)
            root.wm.bringWindow(w.address);
    }

    function openWindow(w: var): void {
        if (w?.isMinimized)
            root.wm.restoreWindow(w.address);
        else if (w)
            root.wm.focusWindow(w.address);
    }

    function maximisedOn(screenName: string): bool {
        return root.windowsOn(screenName).some(t => t.maximized);
    }

    // { look, color, strength } for what is on this screen now
    function lookFor(screenName: string, openSlot: string, saver: bool): var {
        const holds = {
            window: () => root.windowsOn(screenName).length > 0,
            maximised: () => root.maximisedOn(screenName),
            start: () => openSlot === "launcher",
            taskView: () => openSlot === "taskView",
            saver: () => saver
        };
        let state = "desktop";
        for (const s of root.states.slice(1)) {
            if (root.get(`look.${s}`) !== "same" && holds[s]())
                state = s;
        }
        return Object.assign(root.lookOf(state), HighContrast.on ? { look: "normal" } : {});
    }

    function lookOf(state: string): var {
        const from = root.get(`look.${state}`) === "same" ? "desktop" : state;
        return {
            look: root.get(`look.${from}`),
            color: root.get(`color.${from}`),
            strength: root.get(`strength.${from}`) / 100
        };
    }

    // The compositor blurs all bars or none: the bar that needs most decides
    property var shownLooks: ({})
    readonly property string blur: {
        const all = Object.values(root.shownLooks);
        return all.includes("blur") ? "low" : all.some(l => l === "normal" || l === "acrylic") || all.length === 0 ? "on" : "off";
    }

    function report(screenName: string, look: string): void {
        if ((root.shownLooks[screenName] ?? "") === look)
            return;
        const next = Object.assign({}, root.shownLooks);
        if (look === "")
            delete next[screenName];
        else
            next[screenName] = look;
        root.shownLooks = next;
    }

    // How light the wallpaper is behind each bar, 0 to 1. Only worked out while a bar lets it through
    property var backdrops: ({})
    readonly property bool seeThrough: root.states.some(s => ["clear", "tint", "blur"].includes(root.get(`look.${s}`)))

    // Dark parts on a light ground or the other way round? `mode`: what the style has now
    function darkOn(screenName: string, look: var, dark: bool): bool {
        if (!look || look.look === "normal" || look.look === "acrylic")
            return dark;
        const c = Qt.color(look.color);
        const own = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        if (look.look === "opaque")
            return own < 0.55;
        const below = root.backdrops[screenName];
        const cover = look.look === "clear" ? 0 : look.strength;
        if (below === undefined)
            return cover > 0.5 ? own < 0.55 : dark;
        return own * cover + below * (1 - cover) < 0.55;
    }

    readonly property Instantiator backdropReaders: Instantiator {
        model: root.seeThrough ? Quickshell.screens : []

        delegate: QtObject {
            id: reader

            required property var modelData
            readonly property string name: reader.modelData.name
            readonly property string path: {
                const p = String(root.wallpaper?.forScreen?.(reader.name) || root.wallpaper?.current || "").replace(/^file:\/\//, "");
                return root.wallpaper?.stillOf?.(p) ?? p;
            }
            // Told the new path itself: a bound command may still be the old one here
            onPathChanged: reader.look()
            Component.onCompleted: reader.look()

            function look(): void {
                const path = reader.path;
                reader.strip = Qt.rect(0, 0, 0, 0);
                if (path !== "")
                    reader.sizer?.call(["-ping", "-format", "%w %h\n", `${path}[0]`], said => {
                        const [w, h] = said.text.trim().split(" ").map(Number);
                        if (path === reader.path && w > 0 && h > 0)
                            reader.measure(w, h);
                    }, null);
            }

            readonly property bool atTop: root.get("place") === "top"
            property rect strip

            // The part of the picture behind the bar, when it fills the screen
            function measure(w: real, h: real): void {
                const sw = reader.modelData.width;
                const sh = reader.modelData.height;
                const scale = Math.max(sw / w, sh / h);
                const tall = 48 / scale;
                const top = (h - sh / scale) / 2;
                reader.strip = Qt.rect(Math.round((w - sw / scale) / 2), Math.round(reader.atTop ? top : h - top - tall), Math.round(sw / scale), Math.max(1, Math.round(tall)));
            }

            readonly property HelperProcess sizer: HelperProcess {
                script: "identify"
                text: true
                latest: true
            }
            readonly property ColorQuantizer average: ColorQuantizer {
                source: reader.strip.width > 0 ? Qt.resolvedUrl(`file://${reader.path}`) : ""
                imageRect: reader.strip
                depth: 0
                rescaleSize: 64
                onColorsChanged: {
                    const c = colors[0];
                    if (c)
                        root.backdrops = Object.assign({}, root.backdrops, { [reader.name]: 0.299 * c.r + 0.587 * c.g + 0.114 * c.b });
                }
            }
        }
    }

    // --- Clock -----------------------------------------------------------------------------------

    function timeText(date: date, seconds: bool): string {
        return (seconds ? root.clock?.timeWithSeconds(date) : root.clock?.time(date)) ?? "";
    }

    function dateText(date: date, locale: var): string {
        const form = root.get("dateForm");
        // Windows writes the year in full
        const text = form === "none" ? "" : form === "iso" ? Qt.formatDate(date, "yyyy-MM-dd") : form === "long" ? locale.toString(date, "d MMM yyyy")
            : locale.toString(date, locale.dateFormat(Locale.ShortFormat).replace(/\byy\b/, "yyyy"));
        return [root.get("weekday") ? locale.toString(date, "ddd") : "", text].filter(t => t !== "").join(" ");
    }

    // Minutes from UTC of the second clock. Asked again every hour by the clock that shows it: summer time
    property int zoneOffset: 0
    readonly property string zoneName: root.zoneNames[root.get("secondZone")] || root.get("secondZone").split("/").pop().replace(/_/g, " ")

    function zoneDate(date: date): date {
        return new Date(date.getTime() + (root.zoneOffset + date.getTimezoneOffset()) * 60000);
    }

    function readZone(): void {
        if (root.get("secondZone") !== "")
            root.zoneReader.call([`TZ=${root.get("secondZone")}`, "date", "+%z"], said => {
                const m = /^([+-])(\d\d)(\d\d)/.exec(said.text);
                if (m)
                    root.zoneOffset = (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3]));
            }, null);
    }

    readonly property HelperProcess zoneReader: HelperProcess {
        script: "env"
        text: true
        latest: true
    }
}
