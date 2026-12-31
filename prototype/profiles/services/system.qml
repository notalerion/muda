import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string user: "user"
    property string displayName: ""
    property string avatar: ""
    property string uptime: ""
    property real cpuPercent: 0
    property real cpuTemp: 0
    property real memPercent: 0
    property real memUsed: 0
    property real memTotal: 0
    property real storagePercent: 0
    property bool idleInhibit: false
    property bool gameMode: false
    property bool transparencyEffects: true
    property real motionScale: 1

    function setUptimeActive(on) {}
    // Made up, for pictures
    property int statsHolders: 0
    property bool hasGpu: true
    property real gpuPercent: 0
    property real gpuTemp: 52
    property real netDown: 0
    property real netUp: 0

    function setStatsActive(on) {
        statsHolders = Math.max(0, statsHolders + (on ? 1 : -1));
    }

    function setGraphsActive(on) {}

    readonly property var load: ({
            cores: [0.02, 0.05, 0.1, 0.04, 0.3, 0.12, 0.08, 0.22, 0.03, 0.06, 0.18, 0.4, 0.05, 0.09, 0.14, 0.02].map(c => c * 100),
            speed: 1.8e9,
            top: [{ name: "Firefox", cpu: 14 }, { name: "Quickshell", cpu: 11 }, { name: "mpv", cpu: 7 }, { name: "Hyprland", cpu: 3 }]
        })

    function setLoadActive(on) {}

    Timer {
        running: root.statsHolders > 0
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const near = (v, middle) => Math.max(0.02, Math.min(0.98, v + (middle - v) * 0.2 + (Math.random() - 0.5) * 0.15));
            root.cpuPercent = near(root.cpuPercent, 0.3);
            root.gpuPercent = near(root.gpuPercent, 0.2);
            root.memPercent = 0.48;
            root.memTotal = 34359738368;
            root.memUsed = root.memTotal * root.memPercent;
            root.storagePercent = 0.61;
            root.netDown = near(root.netDown / 4e6, 0.4) * 4e6;
            root.netUp = near(root.netUp / 1e6, 0.2) * 1e6;
        }
    }
    function toggleIdleInhibit() {
        idleInhibit = !idleInhibit;
    }

    function toggleGameMode() {
        gameMode = !gameMode;
    }

    // Quick settings: night light, accessibility and projecting
    property bool hasNightLight: true
    property bool nightLight: false
    property bool magnifier: false
    property bool colorFilter: false
    property var displays: ["one", "two"]
    // extend, duplicate, first or second
    property string displayMode: "extend"

    function setNightLight(on) {
        nightLight = Boolean(on);
    }

    function setMagnifier(on) {
        magnifier = Boolean(on);
    }

    function setColorFilter(on) {
        colorFilter = Boolean(on);
    }

    function setDisplayMode(mode) {
        displayMode = String(mode);
    }

    // Segoe Fluent Icons of the owner's own Windows files, "" without them. Never shipped
    property string iconFont: ""
    readonly property string privateDir: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/muda/private`
    readonly property var iconFontPlaces: [Quickshell.env("MUDA_ICON_FONT"), `${root.privateDir}/windows-icons/fonts/SegoeIcons.ttf`, `${root.privateDir}/windows-source/1/Windows/Fonts/SegoeIcons.ttf`].filter(Boolean)
    property int iconFontPlace: 0

    FileView {
        path: root.iconFontPlaces[root.iconFontPlace]
        printErrors: false
        onLoaded: root.iconFont = `file://${path}`
        onLoadFailed: {
            if (root.iconFontPlace < root.iconFontPlaces.length - 1)
                Qt.callLater(() => root.iconFontPlace++);
        }
    }
}
