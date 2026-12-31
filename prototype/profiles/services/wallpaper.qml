import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property string activeProfile: ""
    property var widgets: null
    property string _trackedProfileKey: "default"
    property bool _internalWrite: false

    property string current: ""
    property string currentCommitted: ""
    property bool committed: true
    property var screenWallpapers: ({})
    property var screenWallpapersCommitted: ({})
    property var profileMemory: ({})
    // Canonical item shape: { id, path, relativePath, name, baseName, category, orientation, isImage }
    property var entries: []
    readonly property string shipped: ""
    readonly property string folder: ""
    signal pickerAsked

    function isShipped(path) {
        return false;
    }

    function _normKey(name) {
        const s = String(name ?? "").trim();
        return (s === "" || s === "none") ? "default" : s;
    }

    function _recordCurrentProfile() {
        const key = _normKey(root.activeProfile);
        const nextMem = Object.assign({}, root.profileMemory);
        nextMem[key] = {
            global: root.currentCommitted || root.current,
            screens: Object.assign({}, root.screenWallpapersCommitted)
        };
        root.profileMemory = nextMem;
    }

    onCurrentChanged: {
        root.micaTextures = ({});
        if (!root._internalWrite && root.committed && root.currentCommitted !== root.current)
            root.currentCommitted = root.current;
    }

    onScreenWallpapersChanged: root.micaTextures = ({})

    onActiveProfileChanged: {
        const prevKey = root._trackedProfileKey;
        const nextKey = _normKey(root.activeProfile);
        if (prevKey === nextKey)
            return;

        // Discard uncommitted preview and snapshot outgoing profile
        const nextMem = Object.assign({}, root.profileMemory);
        nextMem[prevKey] = {
            global: root.currentCommitted || root.current,
            screens: Object.assign({}, root.screenWallpapersCommitted)
        };
        root.profileMemory = nextMem;
        root._trackedProfileKey = nextKey;

        root._internalWrite = true;
        const saved = nextMem[nextKey];
        if (saved) {
            const nextGlobal = saved.global || root.currentCommitted || root.current;
            const nextScreens = Object.assign({}, saved.screens || ({}));
            root.screenWallpapersCommitted = nextScreens;
            root.screenWallpapers = Object.assign({}, nextScreens);
            root.currentCommitted = nextGlobal;
            root.current = nextGlobal;
        } else {
            root.screenWallpapersCommitted = ({});
            root.screenWallpapers = ({});
            root.currentCommitted = root.currentCommitted || root.current;
            root.current = root.currentCommitted;
            _recordCurrentProfile();
        }
        root.committed = true;
        root._internalWrite = false;
    }

    function forScreen(screenName) {
        const key = String(screenName ?? "");
        if (key !== "" && root.screenWallpapers && root.screenWallpapers[key])
            return String(root.screenWallpapers[key]);
        return root.current;
    }

    function hasScreenOverride(screenName) {
        const key = String(screenName ?? "");
        return key !== "" && Boolean(root.screenWallpapers && root.screenWallpapers[key]);
    }

    function search(query) {
        const q = String(query ?? "").trim().toLowerCase();
        if (q === "")
            return root.entries;
        return root.entries.filter(e =>
            String(e.name ?? "").toLowerCase().includes(q)
            || String(e.relativePath ?? "").toLowerCase().includes(q)
            || String(e.category ?? "").toLowerCase().includes(q)
        );
    }

    readonly property Component choice: Component {
        WallpaperChoice {
            wallpaper: root
        }
    }
    readonly property var groups: [...new Set(root.entries.map(e => e.category).filter(c => Boolean(c)))]

    function find(query, group, shape) {
        return root.search(query).filter(e => (group === "" || e.category === group) && (shape === "" || e.orientation === shape));
    }

    function wearEverywhere(path) {
        for (const s of Quickshell.screens.filter(s => root.hasScreenOverride(s.name)))
            root.clearScreen(s.name, false);
        root.setWallpaper(path, "", true);
    }

    function adjust() {
        if (root.widgets?.engine)
            root.widgets.engine.adjusting = true;
    }

    function setWallpaper(path, screenName, doCommit) {
        const p = String(path ?? "");
        const scr = String(screenName ?? "");
        root._internalWrite = true;
        if (doCommit === false)
            root.committed = false;
        if (scr !== "") {
            const next = Object.assign({}, root.screenWallpapers);
            if (p === "")
                delete next[scr];
            else
                next[scr] = p;
            root.screenWallpapers = next;
        } else {
            root.current = p;
        }
        if (doCommit !== false) {
            root.currentCommitted = root.current;
            root.screenWallpapersCommitted = Object.assign({}, root.screenWallpapers);
            root.committed = true;
            _recordCurrentProfile();
        }
        root._internalWrite = false;
    }

    function clearScreen(screenName, doCommit) {
        const scr = String(screenName ?? "");
        if (!scr || !root.screenWallpapers || !root.screenWallpapers[scr])
            return;
        const next = Object.assign({}, root.screenWallpapers);
        delete next[scr];
        root.screenWallpapers = next;
        if (doCommit !== false) {
            root.screenWallpapersCommitted = Object.assign({}, root.screenWallpapers);
            root.committed = true;
            _recordCurrentProfile();
        } else {
            root.committed = false;
        }
    }

    function setRandom(screenName, preferPortrait, doCommit) {
        if (!root.entries || root.entries.length === 0)
            return;
        const pool = preferPortrait ? root.entries.filter(e => e.orientation === "portrait") : root.entries;
        const list = pool.length > 0 ? pool : root.entries;
        const pick = list[Math.floor(Math.random() * list.length)];
        if (pick && pick.path)
            setWallpaper(pick.path, screenName, doCommit);
    }

    function commit() {
        root.currentCommitted = root.current;
        root.screenWallpapersCommitted = Object.assign({}, root.screenWallpapers);
        root.committed = true;
        _recordCurrentProfile();
    }

    function reset() {
        root._internalWrite = true;
        root.current = root.currentCommitted;
        root.screenWallpapers = Object.assign({}, root.screenWallpapersCommitted);
        root.committed = true;
        root._internalWrite = false;
    }

    // ---- Cached Windows 11 Mica backdrop textures (tools/mica-bake) ----
    property var micaTextures: ({})
    property string _micaPendingKey: ""
    readonly property string _micaBaker: Qt.resolvedUrl("../../../tools/mica-bake").toString().replace(/^file:\/\//, "")

    function micaFor(screenName, mode, kind) {
        const m = mode === "light" ? "light" : "dark";
        const k = kind === "alt" ? "alt" : "base";
        const scr = String(screenName ?? "");
        const key = scr !== "" ? `${scr}|${m}|${k}` : `${m}|${k}`;
        if (root.micaTextures && root.micaTextures[key])
            return String(root.micaTextures[key]);
        if (root.micaTextures && root.micaTextures[`${m}|${k}`])
            return String(root.micaTextures[`${m}|${k}`]);
        const wp = root.forScreen(scr);
        if (wp !== "")
            root.requestMica(scr, m, k, 1920, 1080);
        return "";
    }

    function requestMica(screenName, mode, kind, width, height) {
        if (micaProc.running)
            return;
        const scr = String(screenName ?? "");
        const wp = root.forScreen(scr);
        if (wp === "")
            return;
        const m = mode === "light" ? "light" : "dark";
        const k = kind === "alt" ? "alt" : "base";
        const key = scr !== "" ? `${scr}|${m}|${k}` : `${m}|${k}`;
        if (root.micaTextures && root.micaTextures[key])
            return;
        root._micaPendingKey = key;
        micaProc.command = [
            "python3",
            root._micaBaker,
            "--wallpaper", wp,
            "--width", String(Math.max(320, Number(width) || 1920)),
            "--height", String(Math.max(240, Number(height) || 1080)),
            "--mode", m,
            "--kind", k
        ];
        micaProc.running = true;
    }

    readonly property Process _micaProc: Process {
        id: micaProc
        stdout: SplitParser {
            onRead: line => {
                const p = String(line).trim();
                if (p !== "" && root._micaPendingKey !== "") {
                    const next = Object.assign({}, root.micaTextures || ({}));
                    next[root._micaPendingKey] = "file://" + p;
                    root.micaTextures = next;
                }
            }
        }
        onExited: root._micaPendingKey = ""
    }
}
