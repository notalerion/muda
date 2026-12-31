pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Config
import Caelestia.Services
import Caelestia.State
import qs.services
import qs.utils

Scope {
    id: root

    property bool active: false
    property int uptimeHolders: 0
    property int statsHolders: 0
    property string gecosName: ""
    readonly property bool wantsUptime: root.active && uptimeHolders > 0

    FileView {
        id: passwdFile

        path: root.active ? "/etc/passwd" : ""
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const target = SysInfo.user;
            if (!target)
                return;
            const lines = text().split("\n");
            for (let i = 0; i < lines.length; i++) {
                const cols = lines[i].split(":");
                if (cols.length >= 5 && cols[0] === target) {
                    const gecos = String(cols[4] ?? "").split(",")[0].trim();
                    root.gecosName = gecos;
                    return;
                }
            }
        }
    }

    onActiveChanged: {
        if (!active) {
            uptimeHolders = 0;
            statsHolders = 0;
            graphHolders = 0;
            loadHolders = 0;
        }
    }

    // Ref-counted hardware stats: ServiceRefs attach only while a visible part holds setStatsActive(true).
    ServiceRef {
        service: (root.active && root.statsHolders > 0) ? Cpu : null
    }

    ServiceRef {
        service: (root.active && root.statsHolders > 0) ? Memory : null
    }

    ServiceRef {
        service: (root.active && root.statsHolders > 0) ? Storage : null
    }

    // Graphics and network cost more to ask, so only who draws them holds them
    property int graphHolders: 0
    readonly property bool graphs: root.active && root.graphHolders > 0

    ServiceRef {
        service: root.graphs ? Gpu : null
    }

    ServiceRef {
        service: root.graphs ? NetworkUsage : null
    }

    function setGraphsActive(on) {
        graphHolders = Math.max(0, graphHolders + (on ? 1 : -1));
    }

    property int loadHolders: 0
    property var load: ({ cores: [], speed: 0, top: [] })

    function setLoadActive(on) {
        loadHolders = Math.max(0, loadHolders + (on ? 1 : -1));
    }

    Process {
        running: root.active && root.loadHolders > 0
        command: [`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`, "task-monitor"]
        stdinEnabled: true
        onStarted: write(JSON.stringify({ do: "view", page: "load", interval: 2 }) + "\n")
        stdout: SplitParser {
            onRead: line => {
                const said = JSON.parse(line);
                if (said.kind === "load")
                    root.load = said;
            }
        }
    }

    readonly property bool hasGpu: root.graphs && Gpu.type !== GpuType.None
    readonly property real gpuPercent: root.graphs ? Gpu.percentage : 0
    readonly property real gpuTemp: root.graphs ? Gpu.temperature : 0
    readonly property real netDown: root.graphs ? NetworkUsage.downloadSpeed : 0
    readonly property real netUp: root.graphs ? NetworkUsage.uploadSpeed : 0

    function setUptimeActive(on) {
        uptimeHolders = Math.max(0, uptimeHolders + (on ? 1 : -1));
    }

    function setStatsActive(on) {
        statsHolders = Math.max(0, statsHolders + (on ? 1 : -1));
    }

    readonly property string user: root.active ? SysInfo.user : ""
    readonly property string displayName: root.active ? (root.gecosName || SysInfo.user) : ""
    readonly property string avatar: root.active ? UserPicture.source : ""
    readonly property string uptime: root.active ? SysInfo.uptimeShort : ""
    readonly property real cpuPercent: (root.active && statsHolders > 0) ? Cpu.percentage : 0
    readonly property real cpuTemp: (root.active && statsHolders > 0) ? Cpu.temperature : 0
    readonly property real memPercent: (root.active && statsHolders > 0) ? Memory.percentage : 0
    readonly property real memUsed: (root.active && statsHolders > 0) ? Memory.used * 1024 : 0
    readonly property real memTotal: (root.active && statsHolders > 0) ? Memory.total * 1024 : 0
    readonly property real storagePercent: (root.active && statsHolders > 0) ? Storage.percentage : 0
    readonly property bool idleInhibit: root.active ? Power.awake : false
    readonly property bool capsLock: root.active && Hypr.capsLock
    readonly property bool numLock: root.active && Hypr.numLock
    readonly property bool gameMode: root.active ? RuntimeState.gameMode : false

    readonly property bool transparencyEffects: GlobalConfig.appearance.transparency.blurEnabled
    readonly property real motionScale: GlobalConfig.appearance.anim.durations.scale

    function toggleIdleInhibit() {
        Power.keepAwake(Power.awake ? -1 : 0);
    }

    function toggleGameMode() {
        RuntimeState.gameMode = !RuntimeState.gameMode;
    }

    // Night light: hyprsunset of the Hyprland project, running only while it is on
    property bool hasNightLight: false
    property bool nightLight: false

    function setNightLight(on) {
        root.nightLight = Boolean(on) && root.hasNightLight;
        nightLightFile.setText(JSON.stringify(root.nightLight));
    }

    Process {
        running: root.active
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => {
            root.hasNightLight = code === 0;
            nightLightFile.path = `${Paths.state}/night-light.json`;
        }
    }

    Process {
        id: warm

        running: root.active && root.nightLight
        command: ["hyprsunset", "-t", "4000"]
        // Another one is running or it cannot start: then it is not on. Asleep with the style it stays chosen
        onExited: Qt.callLater(() => {
            if (root.active && !warm.running)
                root.nightLight = false;
        })
    }

    FileView {
        id: nightLightFile

        printErrors: false
        onLoaded: root.nightLight = root.hasNightLight && text().trim() === "true"
    }

    // Accessibility: both belong to the compositor and end when it reads its configuration again
    property bool magnifier: false
    property bool colorFilter: false

    function setMagnifier(on) {
        root.magnifier = Boolean(on);
        Hypr.extras.message(`eval hl.config({ cursor = { zoom_factor = ${root.magnifier ? 2 : 1} } })`);
    }

    function setColorFilter(on) {
        root.colorFilter = Boolean(on);
        const file = root.colorFilter ? Quickshell.shellPath("assets/shaders/grayscale.frag") : "";
        Hypr.extras.message(`eval hl.config({ decoration = { screen_shader = ${Hypr.luaString(file)} } })`);
    }

    // Projecting. extend, duplicate, first (this screen only) or second (the others only)
    property string displayMode: "extend"
    // The arrangement to go back to, taken before the first change
    property var arrangement: []
    readonly property var displays: !root.active ? [] : root.arrangement.length > 0 ? root.arrangement.map(m => m.output) : [...Hypr.monitors.values].sort((a, b) => a.id - b.id).map(m => m.name)
    // The main screen (displays.qml), as it was before projecting: it may be off now
    property string mainDisplay: ""
    property string mainBefore: ""
    readonly property string firstDisplay: root.displays.find(n => /^(eDP|LVDS|DSI)/.test(n)) ?? root.displays.find(n => n === (root.arrangement.length > 0 ? root.mainBefore : root.mainDisplay)) ?? root.displays[0] ?? ""

    function setDisplayMode(mode) {
        if (mode === root.displayMode || root.displays.length < 2)
            return;
        if (root.arrangement.length === 0) {
            root.mainBefore = root.mainDisplay;
            root.arrangement = [...Hypr.monitors.values].sort((a, b) => a.id - b.id).map(m => {
                const o = m.lastIpcObject;
                return { output: m.name, mode: `${o.width}x${o.height}@${Number(o.refreshRate).toFixed(3)}`, position: `${o.x}x${o.y}`, scale: o.scale, transform: o.transform };
            });
        }
        const first = root.firstDisplay;
        const lines = root.arrangement.map(m => {
            const isFirst = m.output === first;
            const off = (mode === "first" && !isFirst) || (mode === "second" && isFirst);
            const mirror = mode === "duplicate" && !isFirst ? first : "";
            return { off: off, line: `hl.monitor({ output = ${Hypr.luaString(m.output)}, disabled = ${off}, mode = ${Hypr.luaString(m.mode)}, position = ${Hypr.luaString(m.position)}, scale = ${m.scale}, transform = ${m.transform}, mirror = ${Hypr.luaString(mirror)} })` };
        });
        // First on, then off: there is always one screen
        lines.sort((a, b) => Number(a.off) - Number(b.off));
        Hypr.extras.message(`eval ${lines.map(l => l.line).join(" ")}`);
        root.displayMode = mode;
        if (mode === "extend")
            root.arrangement = [];
    }

    Connections {
        target: root.active ? Hypr : null

        function onConfigReloaded(): void {
            root.magnifier = false;
            root.colorFilter = false;
            root.displayMode = "extend";
            root.arrangement = [];
        }
    }

    // The screen in use was pulled out: bring the others back, or everything stays dark
    Connections {
        target: root.active && root.displayMode !== "extend" ? Hyprland : null

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "monitorremoved")
                return;
            const name = event.data.trim();
            const wasOff = root.displayMode === "second" ? name === root.firstDisplay : name !== root.firstDisplay;
            if (!wasOff)
                root.setDisplayMode("extend");
            else
                pulled.restart();
        }
    }

    // Switched off by us or pulled out? The compositor still lists the first kind
    Timer {
        id: pulled

        interval: 500
        onTriggered: Hypr.extras.batchRequest(["j/monitors all"], all => {
            const here = [...(all ?? [])].map(o => o.name);
            if (root.displayMode !== "extend" && here.length > 0 && root.arrangement.some(m => !here.includes(m.output)))
                root.setDisplayMode("extend");
        })
    }

    // Segoe Fluent Icons of the owner's own Windows files, "" without them. Never shipped
    property string iconFont: ""
    readonly property string privateDir: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/muda/private`
    readonly property var iconFontPlaces: [Quickshell.env("MUDA_ICON_FONT"), `${root.privateDir}/windows-icons/fonts/SegoeIcons.ttf`, `${root.privateDir}/windows-source/1/Windows/Fonts/SegoeIcons.ttf`].filter(Boolean)
    property int iconFontPlace: 0

    FileView {
        path: root.active ? root.iconFontPlaces[root.iconFontPlace] : ""
        printErrors: false
        onLoaded: root.iconFont = `file://${path}`
        onLoadFailed: {
            if (root.iconFontPlace < root.iconFontPlaces.length - 1)
                Qt.callLater(() => root.iconFontPlace++);
        }
    }
}
