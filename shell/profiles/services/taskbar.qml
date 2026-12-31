// SPDX-License-Identifier: GPL-3.0-or-later
// What the user chose for the taskbar (Settings > Personalization > Taskbar), for every style.
// Services.qml keeps it on disk (taskbar.json).
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // Only what differs from the defaults below
    property var stored: ({})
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
            hours12: false,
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
    property var wm: null
    property var wallpaper: null
    property var apps: null

    // The service that knows the main screen (displays.qml). The tray and all apps are there
    property var displays: null
    readonly property string mainScreen: root.displays?.main ?? Quickshell.screens[0]?.name ?? ""

    signal changed

    function fits(key: string, value: var): bool {
        const usual = root.defaults[key];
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
        root.stored = next;
        root.changed();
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
        root.stored = next;
        root.changed();
    }

    function touched(group: string): bool {
        return root.groups[group].some(k => k in root.stored);
    }

    function reset(group: string): void {
        const next = Object.assign({}, root.stored);
        for (const key of root.groups[group])
            delete next[key];
        root.stored = next;
        root.changed();
    }

    function restore(value: var): void {
        root.stored = value && typeof value === "object" && !Array.isArray(value) ? value : ({});
    }

    // --- What the bars share -------------------------------------------------------------------

    function windowsOn(screenName: string): var {
        const desk = root.wm?.activeWorkspaceFor?.(screenName);
        return (root.wm?.toplevels ?? []).filter(t => t && !t.isMinimized && t.monitor === screenName && (desk === undefined || t.workspaceId === desk));
    }

    // The programs that run on this screen, in the order they came: [{ key, appId, name, windows, active }]
    function programsOn(screenName: string): var {
        const all = [];
        for (const w of (root.wm?.toplevels ?? []).filter(t => t && t.monitor === screenName)) {
            const appId = root.apps?.desktopId?.(w.appId) || w.appId || w.title;
            const key = String(appId).toLowerCase();
            let own = all.find(p => p.key === key);
            if (!own)
                all.push(own = { key, appId: w.appId, name: w.displayName || w.appId || w.title, windows: [], active: false });
            own.windows.push(w);
            own.active = own.active || w.activated;
        }
        return all;
    }

    // A press on a program: its window, or the one after that in use
    function openProgram(program: var): void {
        const all = program?.windows ?? [];
        root.openWindow(all[(all.findIndex(w => w.activated) + 1) % all.length]);
    }

    function bringWindow(w: var): void {
        if (w)
            root.wm.bringWindow(w.address, w.isMinimized);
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
        return root.lookOf(state);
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
                reader.strip = Qt.rect(0, 0, 0, 0);
                if (reader.path !== "")
                    reader.sizer?.exec(["identify", "-ping", "-format", "%w %h\n", `${reader.path}[0]`]);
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

            readonly property Process sizer: Process {
                stdout: StdioCollector {
                    onStreamFinished: {
                        const [w, h] = text.trim().split(" ").map(Number);
                        if (w > 0 && h > 0)
                            reader.measure(w, h);
                    }
                }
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
        const s = seconds ? ":ss" : "";
        return Qt.formatTime(date, root.get("hours12") ? `h:mm${s} AP` : `HH:mm${s}`);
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
    readonly property string zoneName: root.get("secondZone").split("/").pop().replace(/_/g, " ")

    function zoneDate(date: date): date {
        return new Date(date.getTime() + (root.zoneOffset + date.getTimezoneOffset()) * 60000);
    }

    function readZone(): void {
        if (root.get("secondZone") !== "")
            root.zoneReader.running = true;
    }

    readonly property Process zoneReader: Process {
        environment: ({ TZ: root.get("secondZone") })
        command: ["date", "+%z"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /^([+-])(\d\d)(\d\d)/.exec(text);
                if (m)
                    root.zoneOffset = (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3]));
            }
        }
    }
}
