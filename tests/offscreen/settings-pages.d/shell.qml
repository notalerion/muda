import QtQuick
import Quickshell
import "settings"
import "settings/pages"

ShellRoot {
    id: root

    property bool full: true
    property int visited: 0
    property int asked: -1
    readonly property string shots: Quickshell.env("SHOTS") || ""
    // One look each process, so that they run side by side
    readonly property var runs: [
        { name: "dark", mode: "dark", full: true, width: 1000 },
        { name: "light", mode: "light", full: true, width: 1000 },
        { name: "empty", mode: "dark", full: false, width: 1000 },
        { name: "narrow", mode: "dark", full: true, width: 480 }
    ].filter(r => r.name === Quickshell.env("LOOK"))
    property int run: 0
    property int step: 0
    readonly property var now: root.runs[root.run]

    Kit {
        id: theKit

        modeOverride: root.now.mode
    }

    QtObject {
        id: fakeState

        property var selectedApp: ({ id: "firefox" })

        function go(idx: int, sub: int): void {
            root.asked = idx;
        }
    }

    QtObject {
        id: fakeSys

        readonly property string hostName: "desk"
        readonly property string device: root.full ? "Example Model 5" : ""
        readonly property string osName: "Example Linux"
        readonly property string kernel: "6.18"
        readonly property string firmware: root.full ? "1.20" : ""
        readonly property string shellVersion: "1.0"
        readonly property string processor: root.full ? "Example CPU 8-Core" : ""
        readonly property string memory: "32 GB"
        readonly property string avatar: ""
        readonly property var screens: root.full ? [
            { name: "DP-1", model: "Example 27", width: 2560, height: 1440, x: 0, y: 0, shownWidth: 2560, shownHeight: 1440, refresh: 144, scale: 1, upright: false, brightness: { brightness: 0.6, setBrightness: v => {} } },
            { name: "HDMI-A-1", model: "", width: 1080, height: 1920, x: 2560, y: -200, shownWidth: 1080, shownHeight: 1920, refresh: 60, scale: 1, upright: true, brightness: null }
        ] : []
        readonly property var disks: root.full ? [
            { mount: "nvme0n1", root: true, used: 5e8, total: 9e8, part: 0.55, text: "476 / 858 GB" },
            { mount: "sda", root: false, used: 9.5e8, total: 1e9, part: 0.95, text: "906 / 954 GB" }
        ] : []
        readonly property var tools: root.full ? ["kcm_users", "kcm_filetypes", "kcm_componentchooser", "kcm_autostart", "kcm_clock", "kcm_fonts", "kcm_cursortheme", "kcm_gamecontroller", "kcm_recentFiles", "kcm_wallet", "pavucontrol"] : []
        readonly property bool canUpdate: root.full
        readonly property bool updatesChecked: root.full
        readonly property bool updatesFailed: false
        readonly property bool checkingUpdates: false
        readonly property var updates: root.full ? [{ name: "linux", from: "6.17", to: "6.18" }, { name: "firefox", from: "145", to: "146" }] : []
        readonly property string lastUpdateText: root.full ? "Last updated: 1/2/26" : ""
        readonly property int notificationTime: 5
        readonly property bool notificationsOverFullscreen: true
        readonly property real volumeStep: 0.1
        readonly property real brightnessStep: 0.07
        readonly property real maxVolume: 1
        readonly property string player: "Spotify"
        readonly property var players: root.full ? ["mpv"] : []
        readonly property bool animations: true
        readonly property bool transparency: true
        readonly property bool lockBeforeSleep: true
        readonly property bool awakeWithAudio: false

        function hasTool(name: string): bool {
            return tools.includes(name);
        }
        function isHostName(name: string): bool {
            return true;
        }
        function icon(name: string): string {
            return "";
        }
        function idleEntry(action: string): var {
            return root.full ? {} : null;
        }
        function idleTime(action: string): int {
            return 600;
        }
        property int asked

        function holdDisks(on: bool): void {
            asked++;
        }

        readonly property var apps: !root.full ? [] : [["firefox", "Firefox", "Web browser"], ["org.example.Files", "File Explorer", "Manage files"], ["kitty", "Terminal", "Terminal"], ["mine", "A script with quite a long name that somebody wrote for the household", ""]].map(a => ({ id: a[0], name: a[1], comment: a[2], picture: root.apps.genericIcon, command: [a[0]], categories: a[0] === "kitty" ? ["TerminalEmulator"] : ["FileManager"], pinned: false, hidden: false }))
        readonly property var appInfo: root.full ? ({
                firefox: { kind: "package", package: "firefox", version: "146.0-1", size: 285e6, date: 1794683730, url: "https://example.org" },
                kitty: { kind: "package", package: "kitty", version: "0.50.0-1", size: 85e6, date: 1794683730, url: "" },
                mine: { kind: "own", package: "", version: "", size: 0, date: 1776778253, url: "" }
            }) : ({})
        readonly property var fileTypes: root.full ? [
            { type: "text/html", link: false, ends: [".html", ".htm"], app: "firefox", apps: ["firefox", "kitty"] },
            { type: "text/plain", link: false, ends: [".txt", ".asc"], app: "kitty", apps: ["firefox", "kitty"] },
            { type: "x-scheme-handler/https", link: true, ends: ["HTTPS"], app: "firefox", apps: ["firefox"] }
        ] : []
        readonly property var startupApps: root.full ? [{ id: "a.desktop", name: "Clipboard history", icon: "", comment: "Keeps what was copied", on: true }, { id: "b.desktop", name: "Chat", icon: "", comment: "", on: false }] : []
        readonly property string appsError: ""
        readonly property bool appsReady: true
        readonly property bool appsBusy: false

        property string openedRole: "terminal"
        readonly property var roles: root.full ? ({
                "terminal": { app: "firefox", apps: ["firefox"], kind: "terminal", chosen: true, before: [], get: [{ name: "foot", package: "foot" }] },
                "clock": { app: "", apps: [], kind: "", chosen: false, before: [], get: [{ name: "KClock", package: "kclock" }] }
            }) : ({})

        function roleApp(role: string): string {
            return roles[role]?.app ?? "";
        }

        function app(id: string): var {
            return apps.find(a => a.id === id) ?? null;
        }
        function dayText(seconds: real, whole: bool): string {
            return "11/14/2026";
        }
        function canUninstall(id: string): bool {
            return appInfo[id]?.kind === "package";
        }
        function canSwitchApp(list: string, id: string): bool {
            return true;
        }
        function shellApp(kind: string): string {
            return kind === "terminal" ? "kitty" : "";
        }
        function shellAppText(kind: string): string {
            return "pavucontrol";
        }

        readonly property string timeText: "10:42"
        readonly property string dateText: "Tuesday, December 29"
        readonly property var software: [["Caelestia", "1.0"], ["Qt", "6.9"]]
        readonly property string language: ""
        readonly property var languages: [{ text: "Auto", value: "" }, { text: "English", value: "en" }]
        readonly property var regionKeys: ["clockFormat"]
        readonly property var styles: root.full ? theStyles : null

        function regionEntry(key: string): var {
            return { icon: "schedule", title: "Clock format", sub: "How times are shown", value: 0, choices: [{ text: "Auto", value: 0 }] };
        }
        function holdStyles(on: bool): void {
            asked++;
        }
    }

    QtObject {
        id: theStyles

        readonly property var profiles: [
            { name: "default", label: "Caelestia", state: "ok", mode: "dark", tokens: { bg: "#181926", surface: "#24273a", fg: "#cad3f5", accent: "#8aadf4" }, slots: {} },
            { name: "windows", label: "Windows", state: "ok", mode: "dark", tokens: { bg: "#202020", surface: "#2d2d2d", fg: "#ffffff", accent: "#0078d4" }, slots: { bar: "windows" } },
            { name: "bad", label: "bad", state: "broken", error: "line 3: no JSON", tokens: {}, slots: {} }
        ]
        readonly property string activeProfile: "windows"
        readonly property var slotNames: ["bar", "launcher"]
        readonly property var slotsCatalog: ({ bar: ["nothing", "windows"], launcher: ["windows"] })
        readonly property bool statusIsError: false
        readonly property string statusMessage: ""

        function formatSlotName(slot: string): string {
            return slot;
        }
    }

    readonly property var apps: ({
            genericIcon: Quickshell.env("WALL"),
            iconForAny: names => Quickshell.env("WALL")
        })

    readonly property var fakeServices: ({
            apps: root.apps,
            accounts: theAccounts,
            profile: { mode: root.now.mode },
            system: { user: "user", displayName: "A User", avatar: "", gameMode: true, idleInhibit: false },
            notifications: { dnd: false },
            taskbar: { mainScreen: "", get: k => ({ alignment: "center", appsOn: "main", combine: "always", combineOther: "always" })[k] ?? true },
            tray: { items: [{ id: "one", title: "Clipboard" }], pinnedIds: ["one"] },
            wallpaper: { current: Quickshell.env("WALL"), entries: root.full ? [1, 2, 3, 4, 5, 6].map(n => ({ path: Quickshell.env("WALL"), isImage: true, category: n > 4 ? "nature" : "" })) : [] },
            network: { connected: root.full, type: "wifi", ssid: "Home network" },
            bluetooth: { available: root.full, enabled: true, devices: root.full ? [
                { id: "1", name: "WH-1000XM4", icon: "audio-headphones", connected: true, paired: true, battery: 0.8 },
                { id: "2", name: "Xbox Controller", icon: "input-gaming", connected: false, paired: true, battery: -1 }
            ] : [] },
            power: { profile: "balanced", hasBattery: root.full },
            audio: { volume: 0.6, muted: false, micVolume: 0.4, micMuted: false, sinks: root.full ? [
                { id: "alsa_output.usb", name: "USB Speakers", isDefault: true },
                { id: "bluez_output.1", name: "WH-1000XM4 Headphones", isDefault: false },
                { id: "alsa_output.hdmi", name: "Example 27 (HDMI)", isDefault: false }
            ] : [], sources: root.full ? [{ id: "alsa_input.usb", name: "USB Microphone", isDefault: true }] : [], streams: root.full ? [{ id: "7", name: "Firefox", iconName: "firefox", plays: true, volume: 0.5, muted: false }] : [],
                choices: list => list.map(d => ({ text: d.name, value: d.id })),
                devicesFor: () => root.full ? [{ id: "alsa_output.usb", name: "USB Speakers", isDefault: true }] : [],
                device: () => null }
        })

    QtObject {
        id: theAccounts

        readonly property string state: root.full ? "on" : "missing"
        readonly property var me: root.full ? ({ uid: 1000, name: "user", fullName: "A User", email: "user@example.com", picture: "", admin: true, locked: false, here: true }) : null
        readonly property var others: root.full ? [{ uid: 1001, name: "bob", fullName: "Bob", email: "", picture: "", admin: false, locked: false, here: false }, { uid: 1002, name: "dave", fullName: "", email: "", picture: "", admin: true, locked: false, here: true }] : []
        readonly property var login: ({ can: root.full, on: false, why: "" })
        readonly property string camera: root.full ? "snapshot" : ""
        readonly property var fingers: root.full ? ["right-index-finger"] : null
        readonly property int touches: 0
        readonly property bool learning: false
        readonly property bool busy: false
        readonly property string error: ""
        readonly property string cropper: ""
        readonly property bool can: root.full
        readonly property string trouble: ""
        readonly property var fingerNames: ({ "right-index-finger": "Right index finger", "right-thumb": "Right thumb" })
        readonly property string freeFinger: "right-thumb"

        signal chosen(path: string)

        function refresh(): void {}
        function called(user: var): string { return user?.fullName || user?.name || ""; }
        function about(user: var): var { return [user.name]; }
        function pictureOf(user: var): string { return ""; }
        function nameAllowed(name: string): bool { return true; }
        function nameFrom(fullName: string): string { return fullName; }
    }

    FloatingWindow {
        id: win

        implicitWidth: 1060
        implicitHeight: 1500
        visible: true

        Rectangle {
            id: stage

            width: root.now.width + 40
            height: 1500
            color: theKit.dark ? "#202020" : "#f3f3f3"

            Loader {
                id: loader

                x: 20
                y: 20
                width: root.now.width

                onLoaded: {
                    item.services = Qt.binding(() => root.fakeServices);
                    item.kit = theKit;
                }
            }
        }
    }

    function say(text: string): void {
        console.info("RESULT " + text);
    }

    // Pages of other tickets need services this stand-in does not know
    readonly property var pages: theKit.table.own.filter(p => ![1057].includes(p.index) && !["power", "network", "bluetooth"].includes(p.name) && ![1002, 1003].includes(p.parent))

    function texts(item: Item, list: var): var {
        for (const child of item.children) {
            if (!child.visible)
                continue;
            if (typeof child.text === "string" && child.text !== "" && child.elide !== undefined) {
                const at = child.mapToItem(stage, 0, 0);
                list.push({ text: child.text, x: at.x, right: at.x + child.width });
            }
            texts(child, list);
        }
        return list;
    }

    Timer {
        id: clock

        interval: 60
        running: true
        repeat: true

        property bool drawn: false
        property bool busy: false

        onTriggered: {
            if (busy)
                return;
            const page = root.pages[root.step];
            if (!drawn) {
                root.full = root.now.full;
                loader.source = "";
                loader.setSource(theKit.table.pageUrl(page.index), {
                    nState: fakeState,
                    sys: fakeSys,
                    services: root.fakeServices,
                    kit: theKit
                });
                drawn = true;
                return;
            }
            const label = `${root.now.name} ${page.name}`;
            if (loader.status !== Loader.Ready) {
                root.say(`FAIL ${label}: did not load`);
            } else {
                const list = root.texts(loader.item, []);
                if (list.length === 0)
                    root.say(`FAIL ${label}: no text at all`);
                const wide = list.find(t => t.right > stage.width - 19 || t.x < 19);
                if (wide)
                    root.say(`FAIL ${label}: "${wide.text}" does not fit`);
            }
            const next = () => {
                busy = false;
                drawn = false;
                root.visited++;
                if (++root.step < root.pages.length)
                    return;
                root.step = 0;
                if (root.run + 1 < root.runs.length) {
                    root.run++;
                    return;
                }
                running = false;
                // Storage and Themes ask when they open and when they close
                if (fakeSys.asked < 4)
                    root.say(`FAIL data asked for ${fakeSys.asked} times, not 4`);
                root.say(`done, ${root.visited} pages`);
                Qt.quit();
            };
            if (root.shots === "") {
                next();
                return;
            }
            busy = true;
            settle.after = () => stage.grabToImage(result => {
                    result.saveToFile(`${root.shots}/${root.now.name}-${page.name}.png`);
                    next();
                });
            settle.restart();
        }
    }

    Timer {
        id: settle

        property var after

        interval: 150
        onTriggered: after()
    }
}
