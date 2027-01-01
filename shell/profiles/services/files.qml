// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import Caelestia.I18n
import qs.services
import qs.utils

// The files on the desktop and where they lie: muda-core reads them, desktop_files.py changes them, one after the other.
// What can take long (paste, drop, compress, empty the bin) has a line of its own. Nothing runs before a desktop is shown.
Scope {
    id: root

    property int _refCount: 0
    readonly property bool desktopActive: root._refCount > 0

    property string desktopPath: ""
    property bool desktopExists: false
    property bool desktopDisabled: false
    // Deleted files on drives beside those at home
    property int binsElsewhere: 0
    property int trashAtHome: 0
    readonly property int trashCount: root.trashAtHome + root.binsElsewhere
    onBinsElsewhereChanged: root.entries = root._withBin(root.entries)
    property var entries: []

    property string iconSize: "medium"
    property string sortBy: "name"
    property bool sortAsc: true
    property bool autoArrange: false
    property bool alignToGrid: true
    property bool showIcons: true
    property string style: ""
    // What the style on screen begins with: "desktop" in the tokens of its profile. A style that names showIcons keeps the
    // person's choice for itself, in showIconsIn, by its name
    property var usual: ({})
    property var showIconsIn: ({})
    readonly property bool ownShowIcons: typeof root.usual.showIcons === "boolean" && root.style !== ""
    // { id: { screen, col, row, x, y } }; what it means: shell/pieces/desktop/places.js
    property var positions: ({})
    // Which screens have icons: "own" (each icon where it was put), "main" or "same" (all of them on every screen)
    property string iconsOn: "own"
    // Size, order and arranging for each screen by itself: views, by key of the screen
    property bool perScreen: false
    property var views: ({})
    // Room for icons on each screen, by name, told by the parts that draw them
    property var canvases: ({})
    // The screen whose icons were used last: names, questions and messages show there
    property string activeScreen: ""
    // Icons being dragged now: { items, paths, grabX, grabY }
    property var drag: null
    // The same, kept after it: the drop can come later than the end of the drag
    property var lastDrag: null

    // Size, order and arranging of one screen
    function view(screen: string): var {
        const all = { iconSize: root.iconSize, sortBy: root.sortBy, sortAsc: root.sortAsc, autoArrange: root.autoArrange, alignToGrid: root.alignToGrid, showIcons: root.showIcons };
        const own = root.ownShowIcons ? { showIcons: root.showIconsIn[root.style] ?? root.usual.showIcons } : {};
        return Object.assign(all, root.perScreen ? root.views[screen] : {}, own);
    }

    function setCanvas(name: string, w: real, h: real): void {
        if (w > 0 && h > 0 && (root.canvases[name]?.w !== w || root.canvases[name]?.h !== h))
            root.canvases = Object.assign({}, root.canvases, { [name]: { w, h } });
    }

    function _setView(screen: string, values: var): void {
        if (root.perScreen && screen !== "")
            root.views = Object.assign({}, root.views, { [screen]: Object.assign({}, root.views[screen], values) });
        else
            Object.assign(root, values);
    }

    // New icons go where they were asked for: { col, row, screen }, col -1 is the next free place
    function _place(ids: var, at: var): void {
        const cell = Number(at?.col ?? -1) >= 0 && Number(at?.row ?? -1) >= 0 && !root.view(String(at?.view ?? "")).autoArrange;
        const fresh = ids.map(String).filter(id => id !== "");
        if (!at || fresh.length === 0 || (!cell && !at.screen))
            return;
        const next = Object.assign({}, root.positions);
        fresh.forEach((id, i) => {
            next[id] = Object.assign({}, at.screen ? { screen: String(at.screen) } : {}, cell ? { col: Number(at.col), row: Number(at.row) + i } : {});
        });
        root.savePositions(next);
    }

    // Files dropped on the desktop, or on a folder there. action: "move", "copy", "link", or "auto" (move
    // on the same disk, else copy). sources: paths or file:// addresses
    function dropFiles(action: string, sources: var, folder: string, at: var): void {
        if (sources?.length)
            root._runLong("drop", [action, folder, ...sources], folder === "" ? at : null);
    }

    readonly property int mostDropped: 64 * 1024 * 1024

    // A picture, a link or words out of a program: what shell/pieces/desktop/dragged.js read
    function dropContent(content: var, folder: string, at: var): void {
        const picture = content.bytes ? root._writeForHelper(content.bytes) : "";
        slow.call(["drop-content", folder, picture], said => {
            if (said.unstarted && picture !== "")
                Quickshell.execDetached(["rm", "-f", "--", picture]);
            root._heardLong("drop-content", said, folder === "" ? at : null);
        }, null, JSON.stringify(content.said));
    }

    function _writeForHelper(bytes: var): string {
        const path = `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-dropped-${Date.now()}`;
        handed.path = path;
        handed.setData(bytes);
        handed.path = "";
        return path;
    }

    FileView {
        id: handed

        preload: false
        blockWrites: true
        atomicWrites: false
    }

    property var fallbackClipboardPaths: []
    property bool systemClipboardAvailable: false
    property bool systemClipboardHasFiles: false
    // A picture or words, which become a file; never when marked as a password
    property bool systemClipboardHasContent: false
    readonly property bool canPaste: root.hasClipboardFiles || root.systemClipboardHasContent
    readonly property bool hasClipboardFiles: root.systemClipboardHasFiles || (!root.systemClipboardAvailable && root.fallbackClipboardPaths.length > 0)

    // Paths that are cut: shown pale until they are pasted
    property var cutPaths: []
    // Files of the user's templates folder, for New
    property var templates: []
    property bool canShare: false
    // What undo() would take back: "Delete", "Rename", "Move", "Copy", "New" or ""
    property string undoAction: ""
    // Applications for one file: { path, mime, apps: [{ id, name, icon }], others: [...] }
    property var openWith: ({})
    // What the long-running process does now: "paste", "drop", "drop-content", "compress", "bins" or ""
    readonly property string longTask: slow.running
    readonly property bool pasting: slow.running !== "" || slow.queue.length > 0

    property string pendingRenameId: ""

    signal actionFinished(string action, bool ok, var data)

    // Files opened last, newest first: { path, name, mime, time, apps }. Read only when a part asks
    property var recent: []

    function loadRecent(): void {
        reader.call(["recent", "150"], said => root.recent = Array.isArray(said) ? said : [], null);
    }

    property string _trashInfo: ""

    // Full or empty picture of the Recycle Bin, also when a file manager changes it
    FileSystemModel {
        path: root.desktopActive ? root._trashInfo : ""
        recursive: false
        watchChanges: root.desktopActive && root._trashInfo !== ""
        showHidden: true
        onEntriesChanged: root._changedOutside()
    }

    FileSystemModel {
        readonly property bool wanted: root.desktopActive && root.desktopExists && !root.desktopDisabled

        path: wanted ? root.desktopPath : ""
        recursive: false
        watchChanges: wanted
        showHidden: false
        onEntriesChanged: root._changedOutside()
    }

    function _changedOutside(): void {
        if (root.desktopActive)
            root.refresh();
    }

    function activate(): void {
        root._refCount += 1;
        if (root._refCount === 1)
            root.refresh();
    }

    function deactivate(): void {
        root._refCount = Math.max(0, root._refCount - 1);
    }

    readonly property var _fits: {
        const yesNo = v => typeof v === "boolean";
        const table = v => Boolean(v) && typeof v === "object";
        const oneOf = (...all) => v => all.includes(v);
        return {
            iconSize: oneOf("small", "medium", "large"),
            sortBy: oneOf("name", "size", "type", "mtime"),
            sortAsc: yesNo,
            autoArrange: yesNo,
            alignToGrid: yesNo,
            showIcons: yesNo,
            positions: table,
            iconsOn: oneOf("own", "main", "same"),
            perScreen: yesNo,
            views: table,
            showIconsIn: table
        };
    }

    function _applyLayout(layout: var): void {
        for (const [key, fits] of Object.entries(root._fits)) {
            if (fits(layout?.[key]))
                root[key] = layout[key];
        }
    }

    function _persistLayout(): void {
        const layout = { version: 1 };
        for (const key of Object.keys(root._fits))
            layout[key] = root[key];
        kept.change(layout);
    }

    // Known from the start, without the helper: whoever saves one choice saves all of them
    readonly property alias layoutRead: kept.settled

    Kept {
        id: kept

        name: "desktop-layout"
        onRead: layout => root._applyLayout(layout)
    }

    // screen: key of the screen it was chosen on; counts only while each has its own view
    function setViewOption(key: string, value: var, screen = ""): void {
        if (!root.layoutRead || !["iconSize", "autoArrange", "alignToGrid", "showIcons", "iconsOn", "perScreen"].includes(key) || !root._fits[key](value))
            return;
        if (key === "showIcons" && root.ownShowIcons)
            root.showIconsIn = Object.assign({}, root.showIconsIn, { [root.style]: value });
        else if (key === "iconsOn" || key === "perScreen")
            root[key] = value;
        else
            root._setView(screen, { [key]: value });
        root._persistLayout();
    }

    // Icons stay on their screen and line up there again. isMain: that screen is the main display
    function setSort(field: string, screen = "", isMain = true): void {
        if (!root._fits.sortBy(field))
            return;
        const now = root.view(screen);
        root._setView(screen, { sortBy: field, sortAsc: now.sortBy === field ? !now.sortAsc : true });
        const next = ({});
        for (const [id, p] of Object.entries(root.positions)) {
            if (root.perScreen && screen !== "" && (p.screen ? p.screen !== screen : !isMain))
                next[id] = p;
            else if (p.screen)
                next[id] = { screen: p.screen };
        }
        root.savePositions(next);
    }

    function savePositions(nextPositions: var): void {
        root.positions = Object.assign({}, nextPositions);
        root._persistLayout();
    }

    // moves: [[id before, id now]], "" now: it is gone
    function _keepPlaces(moves: var): void {
        const real = moves.filter(([before, now]) => root.positions[before] && before !== now);
        if (real.length === 0)
            return;
        const next = Object.assign({}, root.positions);
        for (const [before, now] of real) {
            if (now)
                next[now] = next[before];
            delete next[before];
        }
        root.savePositions(next);
    }

    function refresh(): void {
        root._ask("desktop-files", "list");
    }

    function checkClipboard(): void {
        root._ask("check-clipboard", "check-clipboard");
    }

    function openItem(path: string): void {
        root._runOn("open", path);
    }

    function openAsText(path: string): void {
        root._runOn("open-text", path);
    }

    function trustAndOpen(path: string, expectedExec: string, expectedSha256: string): void {
        if (expectedExec !== "" && expectedSha256 !== "")
            root._runOn("trust-and-open", path, [expectedExec, expectedSha256]);
    }

    // This PC
    function openComputer(): void {
        root._run("open-computer", []);
    }

    function openTrash(): void {
        root._run("open-trash", []);
    }

    function openTerminal(dirPath: string): void {
        root._run("open-terminal", dirPath !== "" ? [dirPath] : []);
    }

    function renameItem(oldPath: string, newName: string): void {
        if (newName.trim() !== "")
            root._runOn("rename", oldPath, [newName.trim()]);
    }

    function trashItems(paths: var): void {
        root._runAll("trash", paths);
    }

    function copyItems(paths: var): void {
        root._runAll("copy-clipboard", paths);
    }

    function cutItems(paths: var): void {
        root._run("cut-clipboard", paths);
    }

    function copyAsPath(paths: var): void {
        root._run("copy-path", paths);
    }

    function showProperties(paths: var): void {
        root._run("properties", paths);
    }

    function undo(): void {
        root._run("undo", []);
    }

    // Answers with the number of items and the token that emptyTrash() needs. Ask the user in between
    function askEmptyTrash(): void {
        quick.call(["bins", "ask"], said => root._heardOfBins(said), null);
    }

    // Deletes for good. Only after the user said yes to the question about this token
    function emptyTrash(token: string): void {
        if (token !== "")
            slow.call(["bins", "empty", token], said => root._heardLong("empty-trash", said, null), null);
    }

    function _heardOfBins(said: var): void {
        const empty = said.ok && said.count === 0;
        root._heard("trash-info", empty ? { ok: false, error: Tr.tr("The Recycle Bin is empty") } : said, null);
    }

    function _withBin(entries: var): var {
        return entries.map(e => e.isRecycleBin ? Object.assign({}, e, { size: root.trashCount, iconName: root.trashCount > 0 ? "user-trash-full" : "user-trash" }) : e);
    }

    function shareItems(paths: var): void {
        root._run("share", paths);
    }

    function mailItems(paths: var): void {
        root._run("mail", paths);
    }

    function linkItems(paths: var, at = null): void {
        root._run("link", paths, at);
    }

    function pasteLinks(at = null): void {
        root._run("paste-links", [], at);
    }

    // kind: "folder", "text", "zip", "shortcut" (text = its target) or "template" (text = its name)
    function createNew(kind: string, text: string, col: int, row: int, at = null): void {
        root._run("new-" + kind, kind === "shortcut" || kind === "template" ? [text] : [], Object.assign({ col, row }, at));
    }

    function loadOpenWith(path: string): void {
        if (root.openWith.path !== path)
            root.openWith = ({});
        root._run("open-with-list", [path]);
    }

    function openWithApp(path: string, appId: string, always: bool): void {
        root._run("open-with", [path, appId, ...(always ? ["always"] : [])]);
    }

    // format: "zip" or "tar"
    function compressItems(format: string, paths: var, at = null): void {
        if (paths?.length)
            root._runLong("compress", [format, ...paths], at);
    }

    function pasteItems(col: int, row: int, at = null): void {
        root._runLong("paste", root.systemClipboardAvailable ? [] : root.fallbackClipboardPaths, Object.assign({ col, row }, at));
    }

    function clearPendingRename(): void {
        root.pendingRenameId = "";
    }

    function _run(kind: string, args: var, at = null): void {
        quick.call([kind, ...(args ?? [])], said => root._heard(kind, said, at), null);
    }

    function _runLong(kind: string, args: var, at = null): void {
        slow.call([kind, ...args], said => root._heardLong(kind, said, at), null);
    }

    function _heardLong(kind: string, said: var, at: var): void {
        if (said.ok !== true)
            Copies.broke();
        root._heard(kind, said, at);
    }

    Binding {
        target: Copies
        property: "onDesktop"
        value: root.pasting
    }

    function _runOn(kind: string, path: string, more = []): void {
        if (path !== "")
            root._run(kind, [path, ...more]);
    }

    function _runAll(kind: string, paths: var): void {
        const real = (paths ?? []).map(String).filter(p => p !== "" && p !== "trash:///");
        if (real.length > 0)
            root._run(kind, real);
    }

    // One waiting answer is enough for all who ask
    function _ask(word: string, kind: string): void {
        if (!quick.waits([word]))
            quick.call([word], said => root._heard(kind, said, null), null);
    }

    function _clipboardIs(available: bool, hasFiles: bool, cut: var, hasContent = false): void {
        root.systemClipboardAvailable = available;
        root.systemClipboardHasContent = hasContent;
        root.systemClipboardHasFiles = hasFiles;
        root.cutPaths = cut ?? [];
        if (available)
            root.fallbackClipboardPaths = [];
    }

    readonly property var _answers: ({
            list: said => {
                root.desktopPath = said.desktopDir ?? "";
                root.desktopExists = Boolean(said.exists);
                root.desktopDisabled = Boolean(said.disabled);
                root.trashAtHome = said.trashCount ?? 0;
                root.templates = said.templates ?? [];
                root.canShare = Boolean(said.canShare);
                root.undoAction = said.undo ?? "";
                root._trashInfo = said.trashInfo ?? "";
                root.entries = root._withBin(said.entries ?? []);
            },
            "check-clipboard": said => root._clipboardIs(Boolean(said.available), Boolean(said.hasFiles), said.cut, Boolean(said.hasContent)),
            "cut-clipboard": said => root._clipboardIs(true, true, said.paths),
            "copy-clipboard": said => {
                root._clipboardIs(Boolean(said.systemClipboard), Boolean(said.systemClipboard) || root.systemClipboardHasFiles, []);
                if (!said.systemClipboard)
                    root.fallbackClipboardPaths = said.paths ?? [];
            },
            "open-with-list": said => root.openWith = said,
            rename: said => root._keepPlaces([[said.oldId, said.id]]),
            undo: said => root._keepPlaces((said.renamed ?? []).map(r => [r.oldId, r.id])),
            trash: said => root._keepPlaces((said.trashed ?? []).map(id => [id, ""]))
        })
    readonly property var _changing: ["link", "paste-links", "undo", "rename", "trash", "trust-and-open", "paste", "drop", "drop-content", "compress", "empty-trash"]

    function _heard(kind: string, said: var, at: var): void {
        const ok = said.ok === true;
        const makes = kind.startsWith("new-") || kind === "compress" || kind === "paste" && Boolean(said.id);
        const answer = root._answers[kind];
        if (ok && answer)
            answer(said);
        if (kind === "list" && !ok)
            root._tellUnread(said.unstarted ? "muda-core did not start" : said.error ?? "");
        if (kind === "paste")
            root.cutPaths = [];
        // What came before an error has its place too
        root._place(makes ? [said.id ?? ""] : (said.created ?? []).map(c => c?.id ?? ""), at);
        if (ok && makes)
            root.pendingRenameId = said.id ?? "";
        if (makes || root._changing.includes(kind))
            root.refresh();
        root.actionFinished(kind, ok, said);
    }

    property bool _unreadTold: false

    function _tellUnread(why: string): void {
        console.warn(`[files] the desktop cannot be read: ${why}`);
        if (root._unreadTold)
            return;
        root._unreadTold = true;
        notices.tell(Tr.tr("The desktop cannot be shown"), Tr.tr("Your files are safe, the file manager has them. What went wrong: %1").arg(why), "dialog-warning");
    }

    Notices {
        id: notices

        app: "Muda"
    }

    HelperProcess {
        id: quick

        script: "desktop_files.py"
        others: ({ "desktop-files": `file://${Paths.core}`, bins: `file://${Paths.core}` })
        repeats: true
    }

    HelperProcess {
        id: slow

        script: quick.script
        others: quick.others
        repeats: true
    }

    HelperProcess {
        id: reader

        script: `file://${Paths.core}`
    }
}
