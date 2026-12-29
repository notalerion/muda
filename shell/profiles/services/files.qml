// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models

// Live desktop files & layout service (backed by Caelestia FileSystemModel watcher + tools/desktop-files).
// Stays completely idle (watchChanges=false, zero timers, zero processes) until activated
// by a desktop slot. Paste runs in a separate process so large copies never block
// open, rename, or trash; watcher changes while busy are queued via _refreshPending.
Scope {
    id: root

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
    property var positions: ({})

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

        command: ["python3", Qt.resolvedUrl("recent_files.py").toString().replace(/^file:\/\//, ""), "150"]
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
        const argv = ["python3", helper].concat(args || []);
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
            positions: root.positions || ({})
        });
        root._enqueue("save-layout", ["save-layout", payload], null);
    }

    function refresh(): void {
        root._enqueue("list", ["list"], null);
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

    function linkItems(paths: var): void {
        root._run("link", paths);
    }

    function pasteLinks(): void {
        root._run("paste-links", []);
    }

    // kind: "folder", "text", "zip", "shortcut" (text = its target) or "template" (text = its name)
    function createNew(kind: string, text: string, col: int, row: int): void {
        const args = kind === "shortcut" || kind === "template" ? [String(text ?? "")] : [];
        root._run("new-" + kind, args, { col: col, row: row });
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
    function compressItems(format: string, paths: var): void {
        const helper = root.resolveHelperPath();
        if (helper === "" || !paths || !paths.length)
            return;
        root._pasteQueue = root._pasteQueue.concat([{ kind: "compress", argv: ["python3", helper, "compress", format].concat(paths), meta: null }]);
        root._pumpPasteQueue();
    }

    function pasteItems(col: int, row: int): void {
        const helper = root.resolveHelperPath();
        if (helper === "") {
            root.lastError = "Desktop file helper not found";
            root.actionFinished("paste", false, { ok: false, error: root.lastError });
            return;
        }
        const fallback = root.systemClipboardAvailable ? [] : (root.fallbackClipboardPaths || []);
        const argv = ["python3", helper, "paste"].concat(fallback);
        root._pasteQueue = root._pasteQueue.concat([{ kind: "paste", argv: argv, meta: { col: col, row: row } }]);
        root._pumpPasteQueue();
    }

    function setViewOption(key: string, value: var): void {
        if (key === "iconSize" && (value === "small" || value === "medium" || value === "large"))
            root.iconSize = value;
        else if (key === "autoArrange")
            root.autoArrange = Boolean(value);
        else if (key === "alignToGrid")
            root.alignToGrid = Boolean(value);
        else if (key === "showIcons")
            root.showIcons = Boolean(value);
        else
            return;
        root._persistLayout();
    }

    function setSort(field: string): void {
        if (field !== "name" && field !== "size" && field !== "type" && field !== "mtime")
            return;
        if (root.sortBy === field)
            root.sortAsc = !root.sortAsc;
        else {
            root.sortBy = field;
            root.sortAsc = true;
        }
        root.positions = ({});
        root._persistLayout();
    }

    function savePositions(nextPositions: var): void {
        root.positions = Object.assign({}, nextPositions || ({}));
        root._persistLayout();
    }

    function clearPendingRename(): void {
        root.pendingRenameId = "";
    }

    Process {
        id: helperProc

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

            if (kind === "list" && ok) {
                root.desktopPath = String(parsed.desktopDir ?? "");
                root.desktopExists = Boolean(parsed.exists);
                root.desktopDisabled = Boolean(parsed.disabled);
                root.trashCount = Number(parsed.trashCount ?? 0);
                root.templates = Array.isArray(parsed.templates) ? parsed.templates : [];
                root.canShare = Boolean(parsed.canShare);
                root.undoAction = String(parsed.undo ?? "");
                root._trashInfo = String(parsed.trashInfo ?? "");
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
                        if (task?.meta && Number(task.meta.col) >= 0 && Number(task.meta.row) >= 0 && !root.autoArrange) {
                            const nextPos = Object.assign({}, root.positions || ({}));
                            nextPos[newId] = { col: Number(task.meta.col), row: Number(task.meta.row) };
                            root.positions = nextPos;
                            root._persistLayout();
                        }
                        root.pendingRenameId = newId;
                    }
                }
                root.refresh();
            } else if (kind === "undo") {
                const nextPos = Object.assign({}, root.positions || ({}));
                for (const r of (ok ? parsed.renamed ?? [] : [])) {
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

            if (ok) {
                const created = Array.isArray(parsed.created) ? parsed.created : [];
                if (created.length > 0 && task?.meta && Number(task.meta.col) >= 0 && Number(task.meta.row) >= 0 && !root.autoArrange) {
                    const nextPos = Object.assign({}, root.positions || ({}));
                    for (let i = 0; i < created.length; i++) {
                        const cid = String(created[i]?.id ?? "");
                        if (cid !== "")
                            nextPos[cid] = { col: Number(task.meta.col), row: Number(task.meta.row) + i };
                    }
                    root.positions = nextPos;
                    root._persistLayout();
                }
            }
            root.refresh();
            root.actionFinished(kind, ok, parsed);
            root._pumpPasteQueue();
        }
    }
}
