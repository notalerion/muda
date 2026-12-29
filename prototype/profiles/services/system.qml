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
    function setStatsActive(on) {}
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
