pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme
import qs.components.widgets
import qs.modules.launcher.services
import qs.services as Shell

QtObject {
    id: root

    property bool active: false
    property string activeProfile: ""
    property string mode: "dark"

    readonly property string current: root.active ? Wallpapers.current : ""
    readonly property string currentCommitted: root.active ? Wallpapers.currentCommitted : ""
    readonly property bool committed: root.active ? Wallpapers.committed : true
    readonly property var screenWallpapers: (root.active && ("screenWallpapers" in Wallpapers))
        ? Wallpapers.screenWallpapers
        : ({})

    readonly property var entries: {
        if (!root.active)
            return [];
        const raw = Wallpapers.model.entries;
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const item = root.serializeEntry(raw[i]);
            if (item)
                out.push(item);
        }
        return out;
    }

    function syncBackendProfile(): void {
        if (typeof Wallpapers.setStyleDefaults === "function")
            Wallpapers.setStyleDefaults(Quickshell.shellPath("assets/wallpapers"), root.mode);
        if ("activeProfile" in Wallpapers)
            Wallpapers.activeProfile = root.active ? root.activeProfile : "";
    }

    onActiveChanged: root.syncBackendProfile()
    onActiveProfileChanged: root.syncBackendProfile()
    onModeChanged: root.syncBackendProfile()

    function serializeEntry(e: var): var {
        if (!e)
            return null;
        const p = String(e.path ?? "");
        if (p === "")
            return null;
        const orient = (typeof Wallpapers.mediaOrientation === "function")
            ? String(Wallpapers.mediaOrientation(p))
            : "landscape";
        const cat = (typeof Wallpapers.categoryFor === "function")
            ? String(Wallpapers.categoryFor(e) ?? "")
            : "";
        return {
            id: p,
            path: p,
            relativePath: String(e.relativePath ?? ""),
            name: String(e.name ?? ""),
            baseName: String(e.baseName ?? ""),
            category: cat,
            orientation: orient,
            isImage: e.isImage !== undefined ? Boolean(e.isImage) : true
        };
    }

    function forScreen(screenName: string): string {
        if (!root.active)
            return "";
        const key = String(screenName ?? "");
        if (key !== "" && typeof Wallpapers.wallpaperForScreen === "function")
            return String(Wallpapers.wallpaperForScreen(key));
        return Wallpapers.current;
    }

    function hasScreenOverride(screenName: string): bool {
        if (!root.active)
            return false;
        const key = String(screenName ?? "");
        if (key !== "" && typeof Wallpapers.hasScreenWallpaper === "function")
            return Boolean(Wallpapers.hasScreenWallpaper(key));
        return false;
    }

    function search(query: string): var {
        if (!root.active)
            return [];
        const q = String(query ?? "").trim();
        if (q === "")
            return root.entries;
        const hits = WallpaperSearch.query(q);
        const out = [];
        for (let i = 0; i < hits.length; i++) {
            const item = root.serializeEntry(hits[i]);
            if (item)
                out.push(item);
        }
        return out;
    }

    // The wallpaper of a screen (screenName) as it is seen there, and which part of it that is
    readonly property Component picture: FittedVisual {}

    function fitOf(screenName: string, path: string): var {
        return Shell.WallpaperFit.read(screenName, path);
    }

    // null: the middle again
    function setFit(screenName: string, path: string, fit: var): void {
        Shell.WallpaperFit.put(screenName, path, fit);
    }

    property var chooser: null // opens the picker of pictures
    property string browsedFor: ""

    // Any picture of the user's, for a screen or "" for all
    function browse(screenName: string): void {
        root.browsedFor = String(screenName ?? "");
        root.chooser?.();
    }

    function setWallpaper(path: string, screenName: string, doCommit: var): void {
        if (!root.active)
            return;
        const p = String(path ?? "");
        const scr = String(screenName ?? "");
        const commitNow = doCommit !== false;
        if (scr !== "" && typeof Wallpapers.setWallpaperForScreen === "function")
            Wallpapers.setWallpaperForScreen(scr, p, commitNow);
        else
            Wallpapers.setWallpaper(p, commitNow);
    }

    function clearScreen(screenName: string, doCommit: var): void {
        if (!root.active)
            return;
        const scr = String(screenName ?? "");
        if (scr !== "" && typeof Wallpapers.clearScreenWallpaper === "function")
            Wallpapers.clearScreenWallpaper(scr, doCommit !== false);
    }

    function setRandom(screenName: string, preferPortrait: bool, doCommit: var): void {
        if (!root.active)
            return;
        const scr = String(screenName ?? "");
        const commitNow = doCommit !== false;
        if (scr !== "" && typeof Wallpapers.setRandomForScreen === "function")
            Wallpapers.setRandomForScreen(scr, Boolean(preferPortrait), commitNow);
        else
            Wallpapers.setRandom(commitNow);
    }

    function commit(): void {
        if (!root.active)
            return;
        Wallpapers.commit();
        Colours.commit();
    }

    function reset(): void {
        if (!root.active)
            return;
        Wallpapers.reset();
        Colours.reset();
    }

    // ---- Cached Windows 11 Mica backdrop textures (tools/mica-bake) ----
    property var micaTextures: ({})
    property string _micaPendingKey: ""
    readonly property string _micaBaker: Quickshell.shellPath("../tools/mica-bake")

    function micaFor(screenName: string, mode: string, kind: string): string {
        const m = mode === "light" ? "light" : "dark";
        const k = kind === "alt" ? "alt" : "base";
        const scr = String(screenName ?? "");
        const key = scr !== "" ? `${scr}|${m}|${k}` : `${m}|${k}`;
        if (root.micaTextures && root.micaTextures[key])
            return String(root.micaTextures[key]);
        if (root.micaTextures && root.micaTextures[`${m}|${k}`])
            return String(root.micaTextures[`${m}|${k}`]);
        const wp = root.forScreen(scr);
        if (root.active && wp !== "")
            root.requestMica(scr, m, k, 1920, 1080);
        return "";
    }

    function requestMica(screenName: string, mode: string, kind: string, width: int, height: int): void {
        if (!root.active || micaProc.running)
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
            "--width", String(Math.max(320, width)),
            "--height", String(Math.max(240, height)),
            "--mode", m,
            "--kind", k
        ];
        micaProc.running = true;
    }

    onCurrentChanged: root.micaTextures = ({})
    onScreenWallpapersChanged: root.micaTextures = ({})

    readonly property Process _micaProc: Process {
        id: micaProc
        stdout: SplitParser {
            onRead: line => {
                const p = String(line).trim();
                if (p !== "" && root._micaPendingKey !== "") {
                    const next = Object.assign({}, root.micaTextures || {});
                    next[root._micaPendingKey] = "file://" + p;
                    root.micaTextures = next;
                }
            }
        }
        onExited: root._micaPendingKey = ""
    }
}
