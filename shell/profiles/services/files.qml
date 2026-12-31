// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models

// Live desktop files & layout service (backed by Caelestia FileSystemModel watcher + muda-core desktop-files, which reads, and tools/desktop-files, which changes).
// Stays completely idle (watchChanges=false, zero timers, zero processes) until activated
// by a desktop slot. Paste runs in a separate process so large copies never block
// open, rename, or trash; watcher changes while busy are queued via _refreshPending.
Scope {
    id: root

    property var tr: text => text

    property int _refCount: 0
    readonly property bool desktopActive: root._refCount > 0

    property string desktopPath: ""
    property bool desktopExists: false
    property bool desktopDisabled: false
    property int trashCount: 0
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
        const helper = root.resolveHelperPath();
        if (helper === "" || !sources?.length)
            return;
        root._pasteQueue = root._pasteQueue.concat([{ kind: "drop", argv: ["python3", helper, "drop", action, folder].concat(sources), meta: folder === "" ? at : null }]);
        root._pumpPasteQueue();
    }

    property var fallbackClipboardPaths: []
    property bool systemClipboardAvailable: false
    property bool systemClipboardHasFiles: false
    readonly property bool hasClipboardFiles: root.systemClipboardAvailable
        ? root.systemClipboardHasFiles
        : (root.systemClipboardHasFiles || root.fallbackClipboardPaths.length > 0)

    // Paths that are cut: shown pale until they are pasted
    property var cutPaths: []
    // Files of the user's templates folder, for New
    property var templates: []
    property bool canShare: false
    // What undo() would take back: "Delete", "Rename", "Move", "Copy", "New" or ""
    property string undoAction: ""
    // Applications for one file: { path, mime, apps: [{ id, name, icon }], others: [...] }
    property var openWith: ({})
    // What the long-running process does now: "paste", "compress", "empty-trash" or ""
    readonly property string longTask: String(root._activePaste?.kind ?? "")

    property string pendingRenameId: ""
    property string lastError: ""
    property string lastAction: ""
    property bool busy: false
    property bool pasting: false

    property string _helperPath: ""
    property var _queue: []
    property var _activeTask: null
    property string _stdoutBuf: ""
    property bool _refreshPending: false

    property var _pasteQueue: []
    property var _activePaste: null
    property string _pasteStdoutBuf: ""

    signal actionFinished(string action, bool ok, var data)

    // Files opened last, newest first: { path, name, mime, time, apps }. Read only when a part asks
    property var recent: []

    function loadRecent(): void {
        recentProc.running = true;
    }

    Process {
        id: recentProc

        command: [`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`, "recent", "150"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.recent = JSON.parse(text);
                } catch (e) {
                    root.recent = [];
                }
            }
        }
    }

    property string _trashInfo: ""

    // Full or empty picture of the Recycle Bin, also when a file manager changes it
    FileSystemModel {
        path: root.desktopActive ? root._trashInfo : ""
        recursive: false
        watchChanges: root.desktopActive && root._trashInfo !== ""
        showHidden: true

        onEntriesChanged: {
            if (root.busy)
                root._refreshPending = true;
            else if (root.desktopActive)
                root.refresh();
        }
    }

    // Event-driven directory watcher (QFileSystemWatcher inside Caelestia.Models.FileSystemModel).
    // Active ONLY while a desktop slot is mounted and the Desktop folder exists. Zero polling.
    FileSystemModel {
        id: desktopWatcher

        path: (root.desktopActive && root.desktopExists && !root.desktopDisabled) ? root.desktopPath : ""
        recursive: false
        watchChanges: root.desktopActive && root.desktopExists && !root.desktopDisabled
        showHidden: false

        onEntriesChanged: {
            if (!root.desktopActive)
                return;
            if (root.busy)
                root._refreshPending = true;
            else
                root.refresh();
        }
    }

    FileView {
        id: probeView

        property bool failed: false

        preload: false
        blockLoading: true
        blockAllReads: true
        printErrors: false
        onLoadFailed: failed = true
        onLoaded: failed = false
    }

    function _fileExists(path: string): bool {
        if (!path || path === "")
            return false;
        probeView.failed = false;
        probeView.path = path;
        probeView.reload();
        const raw = probeView.text();
        return !probeView.failed && raw.length > 0;
    }

    function resolveHelperPath(): string {
        if (root._helperPath !== "")
            return root._helperPath;
        const candidates = [];
        const envHelper = String(Quickshell.env("MUDA_DESKTOP_HELPER") || "").trim();
        if (envHelper !== "")
            candidates.push(envHelper);
        const rel = Qt.resolvedUrl("../../../tools/desktop-files").toString().replace(/^file:\/\//, "");
        if (rel !== "")
            candidates.push(rel);
        const shellRel = Quickshell.shellPath("../tools/desktop-files");
        if (shellRel && shellRel !== "")
            candidates.push(shellRel);
        const mudaRoot = String(Quickshell.env("MUDA_ROOT") || "").trim();
        if (mudaRoot !== "")
            candidates.push(`${mudaRoot.replace(/\/+$/, "")}/tools/desktop-files`);

        for (let i = 0; i < candidates.length; i++) {
            if (root._fileExists(candidates[i])) {
                root._helperPath = candidates[i];
                return root._helperPath;
            }
        }
        return "";
    }

    function listDir(path: string): var {
        if (!path || path === "" || path === root.desktopPath)
            return root.entries;
        return [];
    }

    function activate(): void {
        root._refCount += 1;
        if (root._refCount === 1)
            root.refresh();
    }

    function deactivate(): void {
        root._refCount = Math.max(0, root._refCount - 1);
    }

    function _enqueue(kind: string, args: var, meta: var): void {
        const helper = root.resolveHelperPath();
        if (helper === "") {
            root.lastError = "Desktop file helper not found";
            root.actionFinished(kind, false, { ok: false, error: root.lastError });
            return;
        }
        if (kind === "list" || kind === "check-clipboard") {
            for (let i = 0; i < root._queue.length; i++) {
                if (root._queue[i].kind === kind)
                    return;
            }
        }
        const argv = kind === "list" ? [`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`, "desktop-files"] : ["python3", helper].concat(args || []);
        root._queue = root._queue.concat([{ kind: kind, argv: argv, meta: meta || null }]);
        root._pumpQueue();
    }

    function _pumpQueue(): void {
        if (helperProc.running) {
            root.busy = true;
            return;
        }
        if (root._queue.length === 0) {
            if (root._refreshPending && root.desktopActive) {
                root._refreshPending = false;
                root.refresh();
                return;
            }
            root.busy = false;
            return;
        }
        const next = root._queue[0];
        root._queue = root._queue.slice(1);
        root._activeTask = next;
        root._stdoutBuf = "";
        root.busy = true;
        helperProc.began = false;
        helperProc.command = next.argv;
        helperProc.running = true;
    }

    function _pumpPasteQueue(): void {
        if (pasteProc.running) {
            root.pasting = true;
            return;
        }
        if (root._pasteQueue.length === 0) {
            root.pasting = false;
            return;
        }
        const next = root._pasteQueue[0];
        root._pasteQueue = root._pasteQueue.slice(1);
        root._activePaste = next;
        root._pasteStdoutBuf = "";
        root.pasting = true;
        pasteProc.command = next.argv;
        pasteProc.running = true;
    }

    function _applyLayout(layout: var): void {
        if (!layout || typeof layout !== "object")
            return;
        if (layout.iconSize === "small" || layout.iconSize === "medium" || layout.iconSize === "large")
            root.iconSize = layout.iconSize;
        if (layout.sortBy === "name" || layout.sortBy === "size" || layout.sortBy === "type" || layout.sortBy === "mtime")
            root.sortBy = layout.sortBy;
        if (typeof layout.sortAsc === "boolean")
            root.sortAsc = layout.sortAsc;
        if (typeof layout.autoArrange === "boolean")
            root.autoArrange = layout.autoArrange;
        if (typeof layout.alignToGrid === "boolean")
            root.alignToGrid = layout.alignToGrid;
        if (typeof layout.showIcons === "boolean")
            root.showIcons = layout.showIcons;
        if (layout.positions && typeof layout.positions === "object")
            root.positions = layout.positions;
        if (["own", "main", "same"].includes(layout.iconsOn))
            root.iconsOn = layout.iconsOn;
        if (typeof layout.perScreen === "boolean")
            root.perScreen = layout.perScreen;
        if (layout.views && typeof layout.views === "object")
            root.views = layout.views;
        if (layout.showIconsIn && typeof layout.showIconsIn === "object")
            root.showIconsIn = layout.showIconsIn;
    }

    function _persistLayout(): void {
        const payload = JSON.stringify({
            version: 1,
            iconSize: root.iconSize,
            sortBy: root.sortBy,
            sortAsc: root.sortAsc,
            autoArrange: root.autoArrange,
            alignToGrid: root.alignToGrid,
            showIcons: root.showIcons,
            positions: root.positions || ({}),
            iconsOn: root.iconsOn,
            perScreen: root.perScreen,
            views: root.views,
            showIconsIn: root.showIconsIn
        });
        root._enqueue("save-layout", ["save-layout", payload], null);
    }

    // Known from the start, without the helper: whoever saves one choice saves all of them
    property bool layoutRead: false

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/desktop-layout.json`
        printErrors: false
        onLoaded: {
            try {
                if (!root.layoutRead)
                    root._applyLayout(JSON.parse(text()));
            } catch (e) {}
            root.layoutRead = true;
        }
        onLoadFailed: root.layoutRead = true
    }

    function refresh(): void {
        root._enqueue("list", [], null);
    }

    function checkClipboard(): void {
        root._enqueue("check-clipboard", ["check-clipboard"], null);
    }

    function openItem(path: string): void {
        const p = String(path ?? "");
        if (p === "")
            return;
        root._enqueue("open", ["open", p], { path: p });
    }

    function openAsText(path: string): void {
        const p = String(path ?? "");
        if (p === "")
            return;
        root._enqueue("open-text", ["open-text", p], { path: p });
    }

    function trustAndOpen(path: string, expectedExec: string, expectedSha256: string): void {
        const p = String(path ?? "");
        const ex = String(expectedExec ?? "");
        const sha = String(expectedSha256 ?? "");
        if (p === "" || ex === "" || sha === "")
            return;
        root._enqueue("trust-and-open", ["trust-and-open", p, ex, sha], { path: p });
    }

    // This PC
    function openComputer(): void {
        root._enqueue("open-computer", ["open-computer"], null);
    }

    function openTrash(): void {
        root._enqueue("open-trash", ["open-trash"], null);
    }

    function openTerminal(dirPath: string): void {
        const dir = String(dirPath ?? "");
        if (dir !== "")
            root._enqueue("open-terminal", ["open-terminal", dir], { dir: dir });
        else
            root._enqueue("open-terminal", ["open-terminal"], null);
    }

    function createFolder(col: int, row: int): void {
        root._enqueue("new-folder", ["new-folder"], { col: col, row: row });
    }

    function createTextFile(col: int, row: int): void {
        root._enqueue("new-text", ["new-text"], { col: col, row: row });
    }

    function renameItem(oldPath: string, newName: string): void {
        const p = String(oldPath ?? "");
        const n = String(newName ?? "").trim();
        if (p === "" || n === "")
            return;
        root._enqueue("rename", ["rename", p, n], { oldPath: p, newName: n });
    }

    function trashItems(paths: var): void {
        if (!paths || !paths.length)
            return;
        const args = ["trash"];
        for (let i = 0; i < paths.length; i++) {
            const p = String(paths[i] ?? "");
            if (p !== "" && p !== "trash:///")
                args.push(p);
        }
        if (args.length <= 1)
            return;
        root._enqueue("trash", args, { paths: args.slice(1) });
    }

    function copyItems(paths: var): void {
        if (!paths || !paths.length)
            return;
        const clean = [];
        for (let i = 0; i < paths.length; i++) {
            const p = String(paths[i] ?? "");
            if (p !== "" && p !== "trash:///")
                clean.push(p);
        }
        if (clean.length === 0)
            return;
        root._enqueue("copy-clipboard", ["copy-clipboard"].concat(clean), { paths: clean });
    }

    function _run(kind: string, args: var, meta = null): void {
        root._enqueue(kind, [kind].concat(args || []), meta);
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
        root._run("trash-info", []);
    }

    // Deletes for good. Only after the user said yes to the question about this token
    function emptyTrash(token: string): void {
        const helper = root.resolveHelperPath();
        if (helper === "" || token === "")
            return;
        root._pasteQueue = root._pasteQueue.concat([{ kind: "empty-trash", argv: ["python3", helper, "empty-trash", token], meta: null }]);
        root._pumpPasteQueue();
    }

    function shareItems(paths: var): void {
        root._run("share", paths);
    }

    function linkItems(paths: var, at = null): void {
        root._run("link", paths, at);
    }

    function pasteLinks(at = null): void {
        root._run("paste-links", [], at);
    }

    // kind: "folder", "text", "zip", "shortcut" (text = its target) or "template" (text = its name)
    function createNew(kind: string, text: string, col: int, row: int, at = null): void {
        const args = kind === "shortcut" || kind === "template" ? [String(text ?? "")] : [];
        root._run("new-" + kind, args, Object.assign({ col: col, row: row }, at));
    }

    function loadOpenWith(path: string): void {
        if (root.openWith.path !== path)
            root.openWith = ({});
        root._run("open-with-list", [path]);
    }

    function openWithApp(path: string, appId: string, always: bool): void {
        root._run("open-with", [path, appId].concat(always ? ["always"] : []));
    }

    // format: "zip" or "tar". Beside paste, because it can take long
    function compressItems(format: string, paths: var, at = null): void {
        const helper = root.resolveHelperPath();
        if (helper === "" || !paths || !paths.length)
            return;
        root._pasteQueue = root._pasteQueue.concat([{ kind: "compress", argv: ["python3", helper, "compress", format].concat(paths), meta: at }]);
        root._pumpPasteQueue();
    }

    function pasteItems(col: int, row: int, at = null): void {
        const helper = root.resolveHelperPath();
        if (helper === "") {
            root.lastError = "Desktop file helper not found";
            root.actionFinished("paste", false, { ok: false, error: root.lastError });
            return;
        }
        const fallback = root.systemClipboardAvailable ? [] : (root.fallbackClipboardPaths || []);
        const argv = ["python3", helper, "paste"].concat(fallback);
        root._pasteQueue = root._pasteQueue.concat([{ kind: "paste", argv: argv, meta: Object.assign({ col: col, row: row }, at) }]);
        root._pumpPasteQueue();
    }

    // screen: key of the screen it was chosen on; counts only while each has its own view
    function setViewOption(key: string, value: var, screen = ""): void {
        if (!root.layoutRead)
            return;
        if (key === "iconSize" && ["small", "medium", "large"].includes(value))
            root._setView(screen, { iconSize: value });
        else if (key === "showIcons" && root.ownShowIcons)
            root.showIconsIn = Object.assign({}, root.showIconsIn, { [root.style]: Boolean(value) });
        else if (["autoArrange", "alignToGrid", "showIcons"].includes(key))
            root._setView(screen, { [key]: Boolean(value) });
        else if (key === "iconsOn" && ["own", "main", "same"].includes(value))
            root.iconsOn = value;
        else if (key === "perScreen")
            root.perScreen = Boolean(value);
        else
            return;
        root._persistLayout();
    }

    // Icons stay on their screen and line up there again. isMain: that screen is the main display
    function setSort(field: string, screen = "", isMain = true): void {
        if (!["name", "size", "type", "mtime"].includes(field))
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
        root.positions = next;
        root._persistLayout();
    }

    function savePositions(nextPositions: var): void {
        root.positions = Object.assign({}, nextPositions || ({}));
        root._persistLayout();
    }

    function clearPendingRename(): void {
        root.pendingRenameId = "";
    }

    property bool _unreadTold: false

    function _tellUnread(why: string): void {
        console.warn(`[files] the desktop cannot be read: ${why}`);
        if (root._unreadTold)
            return;
        root._unreadTold = true;
        Quickshell.execDetached(["notify-send", "-a", "Muda", "-i", "dialog-warning", "--", root.tr("The desktop cannot be shown"), root.tr("Your files are safe, the file manager has them. What went wrong: %1").arg(why)]);
    }

    Process {
        id: helperProc

        property bool began: false

        onStarted: helperProc.began = true
        // A program that is not there never starts, and no end is told either
        onRunningChanged: {
            if (helperProc.running || helperProc.began || !root._activeTask)
                return;
            const task = root._activeTask;
            root._activeTask = null;
            root.lastAction = task.kind;
            root.lastError = `${task.argv[0].split("/").pop()} did not start`;
            if (task.kind === "list")
                root._tellUnread(root.lastError);
            root.actionFinished(task.kind, false, { ok: false, error: root.lastError });
            Qt.callLater(root._pumpQueue);
        }
        stdout: SplitParser {
            onRead: line => {
                root._stdoutBuf += String(line) + "\n";
            }
        }

        onExited: code => {
            const task = root._activeTask;
            root._activeTask = null;
            const raw = root._stdoutBuf.trim();
            root._stdoutBuf = "";

            let parsed = { ok: false, error: `helper exited with code ${code}` };
            if (raw !== "") {
                try {
                    parsed = JSON.parse(raw);
                } catch (e) {
                    parsed = { ok: false, error: `invalid helper JSON: ${e}` };
                }
            }

            const kind = task ? task.kind : "";
            const ok = Boolean(parsed && parsed.ok);
            root.lastAction = kind;
            root.lastError = ok ? "" : String(parsed?.error ?? "Operation failed");
            if (kind === "list" && !ok)
                root._tellUnread(root.lastError);

            if (kind === "list" && ok) {
                root.desktopPath = String(parsed.desktopDir ?? "");
                root.desktopExists = Boolean(parsed.exists);
                root.desktopDisabled = Boolean(parsed.disabled);
                root.trashCount = Number(parsed.trashCount ?? 0);
                root.templates = Array.isArray(parsed.templates) ? parsed.templates : [];
                root.canShare = Boolean(parsed.canShare);
                root.undoAction = String(parsed.undo ?? "");
                root._trashInfo = String(parsed.trashInfo ?? "");
                if (!root._queue.some(t => t.kind === "save-layout")) // else it is older than what is shown
                    root._applyLayout(parsed.layout);
                root.entries = Array.isArray(parsed.entries) ? parsed.entries : [];
            } else if (kind === "check-clipboard" && ok) {
                root.systemClipboardAvailable = Boolean(parsed.available);
                root.systemClipboardHasFiles = Boolean(parsed.hasFiles);
                root.cutPaths = Array.isArray(parsed.cut) ? parsed.cut : [];
                if (root.systemClipboardAvailable)
                    root.fallbackClipboardPaths = [];
            } else if (kind === "cut-clipboard" && ok) {
                root.systemClipboardAvailable = true;
                root.systemClipboardHasFiles = true;
                root.fallbackClipboardPaths = [];
                root.cutPaths = parsed.paths;
            } else if (kind === "open-with-list" && ok) {
                root.openWith = parsed;
            } else if (kind === "link" || kind === "paste-links") {
                if (ok)
                    root._place((parsed.created ?? []).map(c => c.id), task?.meta);
                root.refresh();
            } else if (kind === "copy-clipboard" && ok) {
                root.cutPaths = [];
                if (parsed.systemClipboard) {
                    root.systemClipboardAvailable = true;
                    root.systemClipboardHasFiles = true;
                    root.fallbackClipboardPaths = [];
                } else {
                    root.systemClipboardAvailable = false;
                    root.fallbackClipboardPaths = Array.isArray(parsed.paths) ? parsed.paths : [];
                }
            } else if (kind.startsWith("new-")) {
                if (ok) {
                    const newId = String(parsed.id ?? "");
                    if (newId !== "") {
                        root._place([newId], task?.meta);
                        root.pendingRenameId = newId;
                    }
                }
                root.refresh();
            } else if (kind === "undo") {
                const nextPos = Object.assign({}, root.positions || ({}));
                for (const r of (ok ? parsed.renamed ?? [] : []).filter(r => r.oldId !== r.id)) {
                    if (nextPos[r.oldId])
                        nextPos[r.id] = nextPos[r.oldId];
                    delete nextPos[r.oldId];
                }
                if (ok && parsed.renamed?.length > 0) {
                    root.positions = nextPos;
                    root._persistLayout();
                }
                root.refresh();
            } else if (kind === "rename") {
                if (ok) {
                    const oldId = String(parsed.oldId ?? "");
                    const newId = String(parsed.id ?? "");
                    if (oldId !== "" && newId !== "" && oldId !== newId && root.positions && root.positions[oldId]) {
                        const nextPos = Object.assign({}, root.positions);
                        nextPos[newId] = nextPos[oldId];
                        delete nextPos[oldId];
                        root.positions = nextPos;
                        root._persistLayout();
                    }
                }
                root.refresh();
            } else if (kind === "trash") {
                if (ok) {
                    const trashed = Array.isArray(parsed.trashed) ? parsed.trashed : [];
                    if (trashed.length > 0 && root.positions) {
                        const nextPos = Object.assign({}, root.positions);
                        let changed = false;
                        for (let i = 0; i < trashed.length; i++) {
                            if (nextPos[trashed[i]]) {
                                delete nextPos[trashed[i]];
                                changed = true;
                            }
                        }
                        if (changed) {
                            root.positions = nextPos;
                            root._persistLayout();
                        }
                    }
                }
                root.refresh();
            } else if (kind === "trust-and-open") {
                root.refresh();
            }

            root.actionFinished(kind, ok, parsed);
            root._pumpQueue();
        }
    }

    // Dedicated process for paste so copying large folders never blocks open/rename/trash.
    Process {
        id: pasteProc

        stdout: SplitParser {
            onRead: line => {
                root._pasteStdoutBuf += String(line) + "\n";
            }
        }

        onExited: code => {
            const task = root._activePaste;
            root._activePaste = null;
            const raw = root._pasteStdoutBuf.trim();
            root._pasteStdoutBuf = "";

            let parsed = { ok: false, error: `paste exited with code ${code}` };
            if (raw !== "") {
                try {
                    parsed = JSON.parse(raw);
                } catch (e) {
                    parsed = { ok: false, error: `invalid paste JSON: ${e}` };
                }
            }

            const ok = Boolean(parsed && parsed.ok);
            const kind = String(task?.kind ?? "paste");
            root.lastAction = kind;
            root.lastError = ok ? "" : String(parsed?.error ?? "Operation failed");
            if (kind === "paste")
                root.cutPaths = [];
            else if (ok && kind === "compress")
                root.pendingRenameId = String(parsed.id ?? "");

            if (ok && kind === "compress")
                root._place([parsed.id ?? ""], task?.meta);
            else if (Array.isArray(parsed.created)) // also what came before an error
                root._place(parsed.created.map(c => c?.id ?? ""), task?.meta);
            root.refresh();
            root.actionFinished(kind, ok, parsed);
            root._pumpPasteQueue();
        }
    }
}
