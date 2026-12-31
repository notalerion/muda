pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
        command: [Paths.core, "task-monitor"]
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

    signal trafficMeasured()

    Connections {
        target: root.graphs ? NetworkUsage.uploadBuffer : null

        function onValuesChanged(): void {
            root.trafficMeasured();
        }
    }

    // [[down, up]] of the last times it was measured, the newest at the end
    function traffic(count: int): var {
        const down = NetworkUsage.downloadBuffer;
        const up = NetworkUsage.uploadBuffer;
        const shown = Math.min(count, down.count, up.count);
        return Array.from({ length: shown }, (_, i) => [down.at(down.count - shown + i), up.at(up.count - shown + i)]);
    }

    function speed(bytes: real): string {
        return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB/s` : `${Math.round(bytes / 1024)} KB/s`;
    }

    function setUptimeActive(on) {
        uptimeHolders = Math.max(0, uptimeHolders + (on ? 1 : -1));
    }

    function setStatsActive(on) {
        statsHolders = Math.max(0, statsHolders + (on ? 1 : -1));
    }

    readonly property string user: root.active ? SysInfo.user : ""
    readonly property string displayName: root.active ? (root.gecosName || SysInfo.user) : ""
    readonly property string avatar: root.active ? UserPicture.source : ""
    readonly property int uptimeSeconds: root.active ? SysInfo.uptimeSeconds : 0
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
    readonly property real motionScale: Saver.motion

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
        nightLightFile.put(root.nightLight);
    }

    Process {
        running: root.active
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => {
            root.hasNightLight = code === 0;
            root.nightLight = root.hasNightLight && nightLightFile.stored === true;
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

    Kept {
        id: nightLightFile

        name: "night-light"
        folder: Paths.state
        onRead: root.nightLight = root.hasNightLight && nightLightFile.stored === true
    }

    // Accessibility: both belong to the compositor
    property real zoom: 1
    readonly property bool magnifier: root.zoom > 1
    property bool colorFilter: false

    function setMagnifier(on) {
        root.zoom = on ? 2 : 1;
        root.sendZoom();
    }

    function sendZoom() {
        Hypr.extras.message(`eval hl.config({ cursor = { zoom_factor = ${root.zoom} } })`);
    }

    onZoomChanged: Sent.hold("zoom", root.magnifier ? root.sendZoom : null)

    function setColorFilter(on) {
        root.colorFilter = Boolean(on);
        root.sendColorFilter();
        Sent.hold("colorFilter", root.colorFilter ? root.sendColorFilter : null);
    }

    function sendColorFilter() {
        const file = root.colorFilter ? Quickshell.shellPath("assets/shaders/grayscale.frag") : "";
        Hypr.extras.message(`eval hl.config({ decoration = { screen_shader = ${Hypr.luaString(file)} } })`);
    }

    // Projecting is the work of displays.qml
    property var screens: null
    readonly property string displayMode: root.screens?.mode ?? "extend"
    readonly property var displays: root.screens?.outputs ?? []
    readonly property string firstDisplay: root.screens?.first ?? ""

    function setDisplayMode(mode) {
        root.screens?.project(mode);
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
