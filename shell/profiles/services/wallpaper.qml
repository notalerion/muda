pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Multimedia
import Caelestia.Scheme
import qs.components.widgets
import qs.services as Shell
import qs.utils
import qs.pieces

QtObject {
    id: root

    property bool active: false
    property var widgets: null
    property string activeProfile: ""
    property string mode: "dark"

    readonly property string current: root.active ? Wallpapers.current : ""
    readonly property var own: Array.from(Wallpapers.model.entries, e => ({ id: e.path, path: e.path, relativePath: e.relativePath, name: e.name, baseName: e.baseName, category: Wallpapers.categoryFor(e), isImage: e.isImage }))
    readonly property var entries: [...root.own, ...root.brought]
    readonly property var groups: [...new Set(root.entries.map(e => e.category).filter(c => c !== ""))]

    // The wallpapers that come with Muda (modules/wallpapers): in a folder of the system where the image brought them, else
    // offered under the path "muda:PREVIEW" with a small picture. Putting one on fetches it into the folder of the user
    readonly property string systemFolder: "/usr/share/muda/wallpapers"
    readonly property string offer: "muda:"
    readonly property string fetcher: `${Paths.modules}/wallpapers/get.py`
    readonly property var collection: {
        const inSystem = new Set(root.wallpapersOf(systemList).map(w => w.files[0].sum));
        return root.wallpapersOf(offeredList).map(w => {
            const there = inSystem.has(w.files[0].sum);
            const path = there ? `${root.systemFolder}/${w.group}/${w.files[0].file}` : root.offer + w.preview;
            return { id: path, path, relativePath: `${w.group}/${w.name}`, name: w.name, baseName: w.name, category: w.group,
                isImage: !root.isFilm(w.files[0].file), offered: !there, preview: w.preview, size: w.files.reduce((sum, f) => sum + f.size, 0),
                own: [`${w.group}/${w.files[0].file}`, w.from] };
        });
    }
    // Without those the user has already in the own folder
    readonly property var brought: {
        const own = new Set(root.own.map(e => e.relativePath));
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

        path: `${Paths.modules}/wallpapers/list.json`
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

    property var toFetch: [] // [{ path, to, put }], put(file) when it is to be worn, at once in `to`
    property var fetching: null

    function fetch(path: string, to: string, put: var): void {
        const later = f => put && f.to === to && f.path !== path ? Object.assign({}, f, { put: null }) : f;
        root.trouble = false;
        previewer.asked = false;
        root.coming = [...root.coming.filter(p => p !== path), path];
        root.toFetch = root.toFetch.filter(f => f.path !== path).map(later);
        if (root.fetching?.path === path)
            root.fetching = { path, to, put };
        else
            root.toFetch = [...root.toFetch, { path, to, put }];
        if (root.fetching)
            root.fetching = later(root.fetching);
        root.fetchNext();
    }

    function fetchAll(): void {
        for (const e of root.offered)
            if (!root.coming.includes(e.path))
                root.fetch(e.path, "", null);
    }

    function fetchNext(): void {
        if (root.fetching || root.toFetch.length === 0)
            return;
        const next = root.toFetch.find(f => f.put) ?? root.toFetch[0];
        root.toFetch = root.toFetch.filter(f => f !== next);
        root.fetching = next;
        getter.call(["one", root.folder, next.path.slice(root.offer.length)], root.fetched);
    }

    function fetched(got: var): void {
        const wanted = root.fetching;
        root.fetching = null;
        root.coming = root.coming.filter(p => p !== wanted.path);
        if (got.path) {
            if (got.folder)
                root.lookAgain();
            wanted.put?.(got.path);
        } else {
            root.trouble = true;
            root.toFetch = [];
            root.coming = [];
        }
        root.fetchNext();
    }

    readonly property HelperProcess _getter: HelperProcess {
        id: getter

        script: `file://${root.fetcher}`
        python: ["python3", "-B"]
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
        Wallpapers.setStyleDefaults(root.shippedFolder, root.mode);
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

    function forScreen(screenName: string): string {
        Wallpapers.current;
        Wallpapers.screenWallpapers;
        return root.active ? Wallpapers.wallpaperForScreen(screenName) : "";
    }

    function hasScreenOverride(screenName: string): bool {
        Wallpapers.screenWallpapers;
        return root.active && Wallpapers.hasScreenWallpaper(screenName);
    }

    // "portrait", "landscape" or "square"
    function shapeOf(path: string): string {
        return Wallpapers.mediaOrientation(path);
    }

    readonly property Component choice: Component {
        WallpaperChoice {
            wallpaper: root
        }
    }

    function search(query: string): var {
        const q = query.trim();
        return q === "" ? root.entries : [...Find.likest(root.own, q, w => w.relativePath), ...Find.find(root.brought, q, w => w.relativePath)];
    }

    function find(query: string, group: string, shape: string): var {
        return root.search(query).filter(e => (group === "" || e.category === group) && (shape === "" || root.shapeOf(e.path) === shape));
    }

    function adjust(): void {
        if (root.widgets?.engine)
            root.widgets.engine.adjusting = true;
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
            root.wantStill(p);
        return made ?? "";
    }

    function wantStill(path: string): void {
        if (root.stills[path] !== undefined || root.wantedStills.includes(path))
            return;
        root.wantedStills.push(path);
        Qt.callLater(root.makeStills);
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

    // Any picture of the user's, for a screen or "" for all
    function browse(screenName: string): void {
        const to = String(screenName ?? "");
        Shell.FilePick.picture(Tr.tr("Choose a picture or a video"), true, path => to !== "" ? root.setWallpaper(path, to) : root.wearEverywhere(path));
    }

    // The picture of one screen, or of all that have none of their own.
    // why: var, what a caller leaves out would come as the text "undefined"
    function setWallpaper(path: string, screenName: var, doCommit: var): void {
        const to = screenName ?? "";
        if (!path.startsWith(root.offer))
            Wallpapers.setWallpaperForScreen(to, path, doCommit !== false);
        else if (doCommit !== false)
            root.fetch(path, to, file => root.setWallpaper(file, to, true));
    }

    // The same on every screen that is there
    function wearEverywhere(path: string, doCommit: var): void {
        if (path.startsWith(root.offer)) {
            if (doCommit !== false)
                root.fetch(path, "", file => root.wearEverywhere(file, true));
            return;
        }
        for (const s of Quickshell.screens)
            Wallpapers.clearScreenWallpaper(s.name, false);
        Wallpapers.setWallpaper(path, doCommit !== false);
    }

    function clearScreen(screenName: string, doCommit: var): void {
        Wallpapers.clearScreenWallpaper(screenName, doCommit !== false);
    }

    function commit(): void {
        Wallpapers.commit();
        Colours.commit();
    }

    function reset(): void {
        Wallpapers.reset();
        Colours.reset();
    }
}
