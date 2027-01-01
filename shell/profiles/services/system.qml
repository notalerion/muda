pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Services
import Caelestia.State
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    required property var night
    required property var zoomHost
    property bool active: false
    property int uptimeHolders: 0
    property int statsHolders: 0
    property string gecosName: ""
    readonly property bool stats: root.active && root.statsHolders > 0
    readonly property bool wantsUptime: root.active && uptimeHolders > 0

    FileView {
        id: passwdFile

        path: "/etc/passwd"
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
        service: root.stats ? Cpu : null
    }

    ServiceRef {
        service: root.stats ? Memory : null
    }

    ServiceRef {
        service: root.stats ? Storage : null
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

    Talker {
        running: root.active && root.loadHolders > 0
        command: [Paths.core, "task-monitor"]
        who: "load"
        onStarted: tell({ do: "view", page: "load", interval: 2 })
        onHeard: said => {
            if (said.kind === "load")
                root.load = said;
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
    readonly property string displayName: root.gecosName || SysInfo.user
    readonly property string avatar: root.active ? UserPicture.source : ""
    readonly property int uptimeSeconds: root.active ? SysInfo.uptimeSeconds : 0
    readonly property string uptime: root.active ? SysInfo.uptimeShort : ""
    readonly property real cpuPercent: root.stats ? Cpu.percentage : 0
    readonly property real cpuTemp: root.stats ? Cpu.temperature : 0
    readonly property real memPercent: root.stats ? Memory.percentage : 0
    readonly property real memUsed: root.stats ? Memory.used * 1024 : 0
    readonly property real memTotal: root.stats ? Memory.total * 1024 : 0
    readonly property real storagePercent: root.stats ? Storage.percentage : 0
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

    // How panels switch it; all of it is in services.nightLight
    readonly property bool hasNightLight: root.night.there
    readonly property bool nightLight: root.night.on

    function setNightLight(on: bool): void {
        root.night.setOn(on);
    }

    // Accessibility: both belong to the compositor; which filter and how strong: services.access.colourFilter
    readonly property bool magnifier: root.zoomHost.zoom > 1
    readonly property bool colorFilter: ColourFilter.on

    function setMagnifier(on) {
        if (Boolean(on) !== root.magnifier)
            root.zoomHost.step(on ? 2 : 0);
    }

    function setColorFilter(on) {
        ColourFilter.setOn(Boolean(on));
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
