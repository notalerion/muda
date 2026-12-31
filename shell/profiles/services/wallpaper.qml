pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Multimedia
import Caelestia.Scheme
import qs.components.widgets
import qs.modules.launcher.services
import qs.services as Shell
import qs.utils

QtObject {
    id: root

    property bool active: false
    property var widgets: null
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
        return [...out, ...root.brought];
    }

    // The wallpapers that come with Muda (modules/wallpapers): in a folder of the system where the image brought them, else
    // offered under the path "muda:PREVIEW" with a small picture. Putting one on fetches it into the folder of the user
    readonly property string systemFolder: "/usr/share/muda/wallpapers"
    readonly property string offer: "muda:"
    readonly property string fetcher: Quickshell.shellPath("../modules/wallpapers/get.py")
    readonly property var collection: {
        const inSystem = new Set(root.wallpapersOf(systemList).map(w => w.files[0].sum));
        return root.wallpapersOf(offeredList).map(w => {
            const there = inSystem.has(w.files[0].sum);
            const path = there ? `${root.systemFolder}/${w.group}/${w.files[0].file}` : root.offer + w.preview;
            return { id: path, path, relativePath: `${w.group}/${w.name}`, name: w.name, baseName: w.name, category: w.group, orientation: "landscape",
                isImage: !root.isFilm(w.files[0].file), offered: !there, preview: w.preview, size: w.files.reduce((sum, f) => sum + f.size, 0),
                own: [`${w.group}/${w.files[0].file}`, w.from] };
        });
    }
    // Without those the user has already in the own folder
    readonly property var brought: {
        const own = new Set(Array.from(Wallpapers.model.entries, e => e.relativePath));
        return root.collection.filter(c => !c.offered || !c.own.some(p => own.has(p)));
    }
    readonly property var offered: root.brought.filter(e => e.offered)
    readonly property real offeredSize: root.offered.reduce((sum, e) => sum + e.size, 0)
    property list<string> coming: [] // paths that are being fetched
    property bool trouble: false // the last one could not be fetched
    property string previewFolder: systemList.text() ? `${root.systemFolder}/previews` : ""

    function wallpapersOf(file: FileView): var {
        try {
            return JSON.parse(file.text() || "{}").wallpapers ?? [];
        } catch (e) {
            return [];
        }
    }

    readonly property FileView _offeredList: FileView {
        id: offeredList

        path: Quickshell.shellPath("../modules/wallpapers/list.json")
        blockLoading: true
        printErrors: false
    }
    readonly property FileView _systemList: FileView {
        id: systemList

        path: `${root.systemFolder}/list.json`
        blockLoading: true
        printErrors: false
    }

    // The small picture of one that came with Muda, a still of any other
    function thumbOf(path: string): string {
        const one = root.collection.find(c => c.path === path);
        if (!one)
            return root.stillOf(path);
        if (root.previewFolder === "")
            Qt.callLater(root.askPreviews);
        return root.previewFolder !== "" ? `${root.previewFolder}/${one.preview}` : "";
    }

    function askPreviews(): void {
        if (!previewer.running && !previewer.asked)
            previewer.running = previewer.asked = true;
    }

    readonly property Process _previewer: Process {
        id: previewer

        property bool asked: false

        command: ["python3", "-B", root.fetcher, "previews", `${Paths.cache}/muda-wallpapers`]
        stdout: SplitParser {
            onRead: line => root.previewFolder = line
        }
    }

    property var toFetch: [] // [{ path, screen, wear }]

    function fetch(path: string, screenName: string, wear: bool): void {
        root.trouble = false;
        previewer.asked = false;
        root.toFetch = [...root.toFetch.map(f => Object.assign({}, f, { wear: f.wear && !(wear && f.screen === screenName) })).filter(f => f.path !== path), { path, screen: screenName, wear }];
        root.coming = [...root.coming.filter(p => p !== path), path];
        if (getter.wanted && getter.wanted.screen === screenName && wear)
            getter.wanted = Object.assign({}, getter.wanted, { wear: getter.wanted.path === path });
        root.fetchNext();
    }

    // For the look without a profile: puts one of `brought` on, everywhere
    function wearBrought(path: string): void {
        if (path.startsWith(root.offer))
            root.fetch(path, "", true);
        else
            Wallpapers.setWallpaper(path);
    }

    function fetchAll(): void {
        for (const e of root.offered)
            if (!root.coming.includes(e.path))
                root.fetch(e.path, "", false);
    }

    function fetchNext(): void {
        if (getter.running || root.toFetch.length === 0)
            return;
        const next = root.toFetch.find(f => f.wear) ?? root.toFetch[0];
        root.toFetch = root.toFetch.filter(f => f !== next);
        getter.wanted = next;
        getter.got = null;
        getter.command = ["python3", "-B", root.fetcher, "one", root.folder, next.path.slice(root.offer.length)];
        getter.running = true;
    }

    readonly property Process _getter: Process {
        id: getter

        property var wanted: null
        property var got: null

        stdout: SplitParser {
            onRead: line => getter.got = JSON.parse(line)
        }
        onExited: {
            const wanted = getter.wanted, got = getter.got;
            getter.wanted = null;
            root.coming = root.coming.filter(p => p !== wanted.path);
            if (got) {
                if (got.folder)
                    root.lookAgain();
                if (wanted.wear)
                    Wallpapers.setWallpaperForScreen(wanted.screen, got.path);
            } else {
                root.trouble = true;
                root.toFetch = [];
                root.coming = [];
            }
            root.fetchNext();
        }
    }

    // It watches only what was there when it was told the place
    function lookAgain(): void {
        Wallpapers.model.path = "";
        Wallpapers.model.path = LibConfig.wallpapersDir;
    }

    readonly property string folder: LibConfig.wallpapersDir
    readonly property string shippedFolder: Quickshell.shellPath("assets/wallpapers")
    // The picture of the style itself, where it has one
    readonly property string shipped: `${root.shippedFolder}/${root.activeProfile}-${root.mode}-landscape.webp`

    // What a style draws over the picture, in the window of the wallpaper: { screen name: Component }
    property var covers: ({})

    function cover(screenName: string, drawing: var): void {
        const next = Object.assign({}, root.covers);
        if (drawing)
            next[screenName] = drawing;
        else
            delete next[screenName];
        root.covers = next;
    }

    property list<string> awaited: [] // screens whose new picture is not loaded yet

    function awaitPicture(screenName: string, coming: bool): void {
        const others = root.awaited.filter(s => s !== screenName);
        root.awaited = coming ? [...others, screenName] : others;
    }

    property var roomsByScreen: ({})

    function lendRoom(screenName: string, place: Item, there: bool): void {
        if (!there && root.roomsByScreen[screenName] !== place)
            return;
        const next = Object.assign({}, root.roomsByScreen);
        if (there)
            next[screenName] = place;
        else
            delete next[screenName];
        root.roomsByScreen = next;
    }

    function isShipped(path: string): bool {
        return String(path ?? "").startsWith(`${root.shippedFolder}/`);
    }

    function syncBackendProfile(): void {
        if (typeof Wallpapers.setStyleDefaults === "function")
            Wallpapers.setStyleDefaults(root.shippedFolder, root.mode);
        if ("activeProfile" in Wallpapers)
            Wallpapers.activeProfile = root.active ? root.activeProfile : "";
    }

    // The usual folder is made when it is missing, else pictures put there later are not noticed. A folder of
    // the user's own is not: its disk may only be unplugged
    readonly property Process _folder: Process {
        readonly property string path: LibConfig.wallpapersDir

        running: [`${Paths.home}/Pictures`, Paths.pictures, Paths.location(StandardPaths.PicturesLocation)].some(p => path === `${p}/Wallpapers`)
        command: ["sh", "-c", '[ -d "$1" ] || { mkdir -p "$1" && echo made; }', "sh", path]
        stdout: SplitParser {
            onRead: root.lookAgain()
        }
    }

    Component.onCompleted: root.syncBackendProfile()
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
        const followed = [Wallpapers.current, Wallpapers.screenWallpapers];
        if (key !== "" && typeof Wallpapers.wallpaperForScreen === "function")
            return String(Wallpapers.wallpaperForScreen(key));
        return followed[0];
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
        return [...out, ...root.searchBrought(q)];
    }

    readonly property Component choice: Component {
        WallpaperChoice {
            wallpaper: root
        }
    }
    readonly property var groups: [...new Set(root.entries.map(e => e.category).filter(c => c !== ""))]

    function find(query: string, group: string, shape: string): var {
        return root.search(query).filter(e => (group === "" || e.category === group) && (shape === "" || e.orientation === shape));
    }

    function wearEverywhere(path: string): void {
        for (const s of Quickshell.screens.filter(s => root.hasScreenOverride(s.name)))
            root.clearScreen(s.name, false);
        root.setWallpaper(path, "", true);
    }

    function adjust(): void {
        if (root.widgets?.engine)
            root.widgets.engine.adjusting = true;
    }

    function searchBrought(query: string): var {
        const words = query.toLowerCase().split(/\s+/);
        return root.brought.filter(c => words.every(w => c.relativePath.toLowerCase().includes(w)));
    }

    // The wallpaper of a screen (screenName) as it is seen there, and which part of it that is
    readonly property Component picture: FittedVisual {}

    // A picture (Image) cannot show a film: this is the path of a still of it, "" until it is made. Pictures stay as they are
    readonly property string currentStill: root.stillOf(root.current)
    readonly property Component film: Visual { // for while the pointer is on it
        playing: true
    }
    property var stills: ({})
    property var wantedStills: []

    function isFilm(path: string): bool {
        return /\.(mp4|webm|mkv|mov|avi|m4v|gif)$/i.test(path);
    }

    function stillOf(path: string): string {
        const p = String(path ?? "").replace(/^file:\/\//, "");
        if (p.startsWith(root.offer))
            return root.thumbOf(p);
        if (!root.isFilm(p))
            return p;
        const made = root.stills[p];
        if (made === undefined)
            Qt.callLater(root.wantStill, p);
        return made ?? "";
    }

    function wantStill(path: string): void {
        if (root.stills[path] !== undefined || root.wantedStills.includes(path))
            return;
        root.wantedStills.push(path);
        root.makeStills();
    }

    function makeStills(): void {
        if (stillMaker.running || root.wantedStills.length === 0)
            return;
        stillMaker.asked = root.wantedStills.splice(0);
        stillMaker.command = ["sh", "-c", `d=$1; shift; mkdir -p "$d"
            while [ $# -gt 0 ]; do
                o=$d/$2.jpg
                [ "$o" -nt "$1" ] || { nice ffmpeg -v error -nostdin -y -ss 1 -i "$1" -frames:v 1 -vf "scale='min(1920,iw)':-2" -q:v 3 "$o.new.jpg" && [ -s "$o.new.jpg" ] || nice ffmpeg -v error -nostdin -y -i "$1" -frames:v 1 -q:v 3 "$o.new.jpg"; } && [ ! -s "$o.new.jpg" ] || mv "$o.new.jpg" "$o"
                [ -s "$o" ] && echo "$1"
                shift 2
            done`, "sh", root.stillFolder].concat(...stillMaker.asked.map(p => [p, Qt.md5(p)]));
        stillMaker.running = true;
    }

    readonly property string stillFolder: `${Paths.cache}/stills`
    readonly property Process _stillMaker: Process {
        id: stillMaker

        property var asked: []

        stdout: SplitParser {
            onRead: line => root.stills = Object.assign({}, root.stills, { [line]: `${root.stillFolder}/${Qt.md5(line)}.jpg` })
        }
        onExited: root.makeStills()
    }

    function fitOf(screenName: string, path: string): var {
        return Shell.WallpaperFit.read(screenName, path) ?? root.autoFit(screenName, path);
    }

    // What is shown while nobody has chosen; null: the middle
    function autoFit(screenName: string, path: string): var {
        return Shell.WallpaperFit.auto(screenName, path);
    }

    // null: as while nobody has chosen
    function setFit(screenName: string, path: string, fit: var): void {
        Shell.WallpaperFit.put(screenName, path, fit);
    }

    signal pickerAsked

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
        if (p.startsWith(root.offer)) {
            if (commitNow)
                root.fetch(p, scr, true);
            return;
        }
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
        const all = root.entries.filter(e => !e.offered);
        const upright = preferPortrait ? all.filter(e => e.orientation === "portrait") : [];
        const pool = upright.length > 0 ? upright : all;
        if (pool.length > 0)
            root.setWallpaper(pool[Math.floor(Math.random() * pool.length)].path, screenName, doCommit);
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
    property var _micaFailed: ({}) // not asked for again until the wallpaper changes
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
        const wp = root.stillOf(root.forScreen(scr));
        if (root.active && wp !== "")
            root.requestMica(scr, m, k, 1920, 1080);
        return "";
    }

    function requestMica(screenName: string, mode: string, kind: string, width: int, height: int): void {
        if (!root.active || micaProc.running)
            return;
        const scr = String(screenName ?? "");
        const wp = root.stillOf(root.forScreen(scr));
        if (wp === "")
            return;
        const m = mode === "light" ? "light" : "dark";
        const k = kind === "alt" ? "alt" : "base";
        const key = scr !== "" ? `${scr}|${m}|${k}` : `${m}|${k}`;
        if (root.micaTextures && root.micaTextures[key])
            return;
        if (root._micaFailed[key])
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

    onCurrentChanged: root.dropMica()
    onScreenWallpapersChanged: root.dropMica()

    // One that is being made now shows the wallpaper before
    function dropMica(): void {
        root._micaPendingKey = "";
        root._micaFailed = ({});
        root.micaTextures = ({});
    }

    readonly property Process _micaProc: Process {
        id: micaProc

        property bool made: false

        stdout: SplitParser {
            onRead: line => {
                const p = String(line).trim();
                if (p !== "" && root._micaPendingKey !== "") {
                    const next = Object.assign({}, root.micaTextures || {});
                    next[root._micaPendingKey] = "file://" + p;
                    root.micaTextures = next;
                    micaProc.made = true;
                }
            }
        }
        onExited: {
            // Only one at a time: whoever was turned away (another screen, a new wallpaper) asks again.
            // Not after a failure, that would never end
            const again = micaProc.made || root._micaPendingKey === "";
            // `running` is part of the bindings that ask: the end of this one asks at once again
            if (!again)
                root._micaFailed[root._micaPendingKey] = true;
            micaProc.made = false;
            root._micaPendingKey = "";
            if (again)
                Qt.callLater(() => root.micaTextures = Object.assign({}, root.micaTextures));
        }
    }
}
