// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 Desktop surface: Recycle Bin + Desktop folder icons on WlrLayer.Bottom,
// select (click, Ctrl/Shift, rubber-band marquee), drag and drop between screens and programs,
// inline rename (F2), open (double-click/Enter), and WinUI 3 right-click context menu on WlrLayer.Overlay.
// Zero polling timers, zero cost at rest (context menu PanelWindow unmapped when closed).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"
import "../icons.js" as Icons

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    // Other styles draw with the same engine (../nothing, ../default): the colours and shape of the menu
    // (WMenuFlyout.skin), and { font, capitals, radius, mark } of icons and selection
    property var menuSkin: null
    property var tileSkin: null
    readonly property color mark: root.tileSkin?.mark ?? "#0078D4"

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-desktop-windows"
    readonly property int reportedExclusiveZone: 0

    readonly property string screenName: root.screen ? root.screen.name : ""
    // Main display and the screens as the icons see them
    readonly property var files: root.services?.files ?? null
    readonly property string mainName: String(root.services?.displays?.main || (Quickshell.screens[0]?.name ?? ""))
    readonly property string iconsOn: root.tokens?.iconsOnAllScreens ? "same" : String(root.files?.iconsOn ?? "own")
    readonly property var desks: {
        const known = root.services?.displays?.list ?? [];
        const all = [...Quickshell.screens];
        const main = all.some(s => s.name === root.mainName) ? root.mainName : all[0]?.name;
        return all.map(s => {
            const key = String(known.find(k => k.name === s.name)?.key ?? s.name);
            const room = root.files?.canvases?.[s.name];
            return { name: s.name, key, main: s.name === main, w: room?.w ?? s.width, h: room?.h ?? s.height - 48, view: root.files?.view?.(key) ?? root.plainView };
        });
    }
    readonly property var plainView: ({ iconSize: "medium", sortBy: "name", sortAsc: true, autoArrange: false, alignToGrid: true, showIcons: true })
    readonly property var desk: root.desks.find(d => d.name === root.screenName) ?? ({ name: root.screenName, key: root.screenName, main: false, w: 0, h: 0, view: root.plainView })
    readonly property bool showIconsOnThisScreen: root.iconsOn !== "main" || root.desk.main
    // Names, questions and messages show on one screen: where the icons were used last
    readonly property bool inUse: root.desks.some(d => d.name === root.files?.activeScreen) ? root.files.activeScreen === root.screenName : root.desk.main

    function use(): void {
        if (root.files)
            root.files.activeScreen = root.screenName;
    }

    // Where new files of this screen go
    function spot(): var {
        return { screen: root.desk.main || root.iconsOn !== "own" ? "" : root.desk.key, view: root.desk.key };
    }

    // Reactive properties read from services.files with safe defaults if service is stubbed/missing
    // Drives that are plugged in, when the user wants them here (Settings, AutoPlay)
    readonly property var driveEntries: !root.services?.devices?.onDesktop ? [] : [].concat(...root.services.devices.drives.map(d => d.volumes.map(v => ({
                        id: `drive:${v.device}`,
                        path: v.mount,
                        name: root.services.devices.title(v, d),
                        displayName: root.services.devices.title(v, d),
                        isDir: true,
                        isDrive: true,
                        driveId: d.id,
                        device: v.device,
                        isRecycleBin: false,
                        size: v.size,
                        mtime: 0,
                        typeGroup: "0-system",
                        iconName: "drive-removable-media",
                        fallbackGlyph: "folder"
                    }))))
    readonly property var pcEntries: !root.services?.devices?.pcOnDesktop ? [] : [{
            id: "__this_pc__",
            path: "/",
            name: root.tr("This PC"),
            displayName: root.tr("This PC"),
            isDir: true,
            isPc: true,
            isRecycleBin: false,
            size: 0,
            mtime: 0,
            typeGroup: "0-system",
            iconName: "computer",
            fallbackGlyph: "folder"
        }]
    readonly property var rawEntries: [...root.pcEntries, ...(root.services?.files?.entries ?? []), ...root.driveEntries]
    readonly property bool autoArrange: root.desk.view.autoArrange
    readonly property bool alignToGrid: root.desk.view.alignToGrid
    readonly property bool showIcons: root.desk.view.showIcons
    readonly property var savedPositions: root.services?.files?.positions ?? ({})
    readonly property bool canPaste: Boolean(root.services?.files?.hasClipboardFiles)
    readonly property bool pasting: Boolean(root.services?.files?.pasting)
    readonly property string desktopPath: String(root.services?.files?.desktopPath ?? "")

    // Windows 11 100% scale grid metrics
    readonly property var metrics: Icons.metrics(root.desk.view.iconSize)
    readonly property int iconPx: root.metrics.iconPx
    readonly property int cellW: root.metrics.cellW
    readonly property int cellH: root.metrics.cellH
    readonly property int marginLeft: Icons.MARGIN
    readonly property int marginTop: Icons.MARGIN

    property bool _activatedService: false
    property var selectedIds: []
    property string focusedId: ""
    property string renamingId: ""
    readonly property var renamingItem: root.renamingId !== "" ? root.findLayoutItem(root.renamingId) : null
    property bool desktopFocused: false

    // Icon under the pointer that takes what is dragged: the Recycle Bin or a folder
    property string dropId: ""

    // Context menu state (Overlay PanelWindow is loaded ONLY while menuOpen is true)
    property bool menuOpen: false
    property real menuX: 0
    property real menuY: 0
    property string menuTargetType: "desktop" // "desktop" | "item" | "recycleBin"
    property var menuTargetEntry: null
    property bool menuClassic: false
    property int menuGridCol: -1
    property int menuGridRow: -1

    // Notice banner for non-destructive warnings (e.g. rename collision)
    property string noticeText: ""
    readonly property Timer noticeEnd: Timer {
        interval: 8000
        running: root.noticeText !== ""
        onTriggered: root.noticeText = ""
    }
    // Untrusted .desktop shortcut confirmation prompt (null at rest)
    property var trustPrompt: null
    // "Choose another app" for this path, and "Create Shortcut" for this place on the grid
    property string chooserPath: ""
    property var shortcutPrompt: null
    // Emptying the Recycle Bin: asked for on this screen, then { count, token } of the question
    property bool emptyAsked: false
    property var emptyPrompt: null

    readonly property bool visible: root.committed
    readonly property bool backingWindowVisible: desktopWin.backingWindowVisible

    function syncTheme(): void {
        // Dialogs and the name field take the font of the other style too
        Looks.sync(root.tileSkin ? Object.assign({}, root.tokens, { fontFamily: root.tileSkin.font }) : root.tokens, root.services, root.bus);
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function activateFilesService(): void {
        if (root._activatedService || !root.committed)
            return;
        root._activatedService = true;
        if (root.services?.files && typeof root.services.files.activate === "function")
            root.services.files.activate();
    }

    Component.onCompleted: {
        root.syncTheme();
        root.activateFilesService();
    }

    onCommittedChanged: root.activateFilesService()
    onTokensChanged: root.syncTheme()

    Component.onDestruction: {
        if (root._activatedService && root.services?.files && typeof root.services.files.deactivate === "function")
            root.services.files.deactivate();
    }

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    Connections {
        target: root.services?.files ?? null

        function onActiveScreenChanged(): void {
            if (root.files.activeScreen !== root.screenName) {
                root.clearSelection();
                root.closeMenu();
            }
        }

        function onPendingRenameIdChanged(): void {
            const pid = String(root.services?.files?.pendingRenameId ?? "");
            if (pid !== "" && root.inUse) {
                root.selectedIds = [pid];
                root.focusedId = pid;
                root.renamingId = pid;
                if (typeof root.services.files.clearPendingRename === "function")
                    root.services.files.clearPendingRename();
            }
        }

        function onActionFinished(action: string, ok: bool, data: var): void {
            if (action === "empty-trash" && !data?.askAgain)
                root.emptyAsked = false;
            if (action === "trash-info" || (action === "empty-trash" && data?.askAgain)) {
                if (root.emptyAsked && data?.token)
                    root.emptyPrompt = { count: Number(data.count), token: String(data.token) };
                else if (root.emptyAsked)
                    root.noticeText = String(data?.error ?? "");
                if (!root.emptyPrompt)
                    root.emptyAsked = false;
            } else if (action === "open" && !ok && data && data.needsTrust && root.inUse) {
                root.noticeText = "";
                root.trustPrompt = {
                    path: String(data.path ?? ""),
                    name: String(data.name ?? ""),
                    execPreview: String(data.execPreview ?? ""),
                    workDir: String(data.workDir ?? ""),
                    sha256: String(data.sha256 ?? "")
                };
            } else if (action === "open" && !ok && data?.needsApp) {
                // Nothing opens this type: ask which program should
                if (root.showIconsOnThisScreen)
                    root.chooserPath = String(data.path);
            } else if (!ok && data && data.error && action !== "list" && action !== "check-clipboard" && root.inUse) {
                root.noticeText = String(data.error);
            } else if (ok) {
                root.noticeText = "";
            }
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            // Opening another flyout (Start, Quick Settings, etc.) dismisses the desktop context menu.
            if (isOpen && slot !== "desktop" && (screenName === "" || screenName === root.screenName))
                root.closeMenu();
        }
    }

    function isSelected(id: string): bool {
        return root.selectedIds.indexOf(id) >= 0;
    }

    readonly property var laid: Icons.layout(root.rawEntries, root.savedPositions, root.desks, root.iconsOn)
    readonly property var laidOutItems: root.laid[root.screenName] ?? []

    function findLayoutItem(id: string): var {
        for (let i = 0; i < root.laidOutItems.length; i++) {
            if (root.laidOutItems[i].id === id)
                return root.laidOutItems[i];
        }
        return null;
    }

    function selectTile(id: string, modifiers: int): void {
        root.use();
        root.noticeText = "";
        root.closeMenu();
        if (root.renamingId !== "" && root.renamingId !== id)
            root.renamingId = "";
        if (modifiers & Qt.ControlModifier) {
            const next = root.selectedIds.slice();
            const idx = next.indexOf(id);
            if (idx >= 0)
                next.splice(idx, 1);
            else
                next.push(id);
            root.selectedIds = next;
        } else if ((modifiers & Qt.ShiftModifier) && root.focusedId !== "") {
            const ids = root.laidOutItems.map(it => it.id);
            const a = ids.indexOf(root.focusedId);
            const b = ids.indexOf(id);
            if (a >= 0 && b >= 0) {
                const lo = Math.min(a, b);
                const hi = Math.max(a, b);
                root.selectedIds = ids.slice(lo, hi + 1);
            } else {
                root.selectedIds = [id];
            }
        } else {
            root.selectedIds = [id];
        }
        root.focusedId = id;
        desktopFocusScope.forceActiveFocus();
    }

    function clearSelection(): void {
        root.selectedIds = [];
        root.renamingId = "";
        root.noticeText = "";
    }

    function openEntry(entry: var): void {
        if (!entry || !root.services?.files)
            return;
        if (entry.isPc) {
            root.services.files.openComputer();
        } else if (entry.isDrive) {
            root.services.devices.open(entry.device);
        } else if (entry.isRecycleBin) {
            if (typeof root.services.files.openTrash === "function")
                root.services.files.openTrash();
        } else if (typeof root.services.files.openItem === "function") {
            root.services.files.openItem(String(entry.path ?? ""));
        }
    }

    function selectedFilePaths(): var {
        const out = [];
        for (let i = 0; i < root.laidOutItems.length; i++) {
            const it = root.laidOutItems[i];
            if (!it.entry.isRecycleBin && !it.entry.isDrive && !it.entry.isPc && root.isSelected(it.id))
                out.push(String(it.entry.path ?? ""));
        }
        return out;
    }

    function beginRenameSelected(): void {
        if (root.selectedIds.length !== 1)
            return;
        const item = root.findLayoutItem(root.selectedIds[0]);
        if (!item || item.entry.isRecycleBin || item.entry.isDrive || item.entry.isPc)
            return;
        root.closeMenu();
        root.renamingId = item.id;
    }

    function commitRenameFor(entry: var, newName: string): void {
        root.renamingId = "";
        const cleaned = String(newName ?? "").trim();
        if (!entry || entry.isRecycleBin || cleaned === "" || cleaned === String(entry.name ?? ""))
            return;
        if (root.services?.files && typeof root.services.files.renameItem === "function")
            root.services.files.renameItem(String(entry.path ?? ""), cleaned);
    }

    function trashSelected(): void {
        const paths = root.selectedFilePaths();
        if (paths.length === 0)
            return;
        if (root.services?.files && typeof root.services.files.trashItems === "function")
            root.services.files.trashItems(paths);
        root.selectedIds = [];
    }

    function copySelected(): void {
        const paths = root.selectedFilePaths();
        if (paths.length === 0)
            return;
        if (root.services?.files && typeof root.services.files.copyItems === "function")
            root.services.files.copyItems(paths);
    }

    function cutSelected(): void {
        const paths = root.selectedFilePaths();
        if (paths.length > 0)
            root.services?.files?.cutItems(paths);
    }

    function showSelectedProperties(): void {
        if (root.isSelected("__this_pc__") && root.selectedIds.length === 1)
            return root.services?.session?.openSettings("about");
        const paths = root.isSelected("__recycle_bin__") && root.selectedIds.length === 1 ? ["trash:///"] : root.selectedFilePaths();
        if (paths.length > 0)
            root.services?.files?.showProperties(paths);
    }

    // What lies at a point of the desktop: its menu
    function openMenuAt(px: real, py: real): void {
        const hit = root.showIcons ? root.laidOutItems.find(it => px >= it.x && px < it.x + root.cellW && py >= it.y && py < it.y + root.cellH) : null;
        if (!hit) {
            root.clearSelection();
            root.openContextMenu(px, py, "desktop", null);
            return;
        }
        if (!root.isSelected(hit.id)) {
            root.selectedIds = [hit.id];
            root.focusedId = hit.id;
        }
        root.openContextMenu(px, py, hit.entry.isPc ? "pc" : hit.entry.isDrive ? "drive" : hit.entry.isRecycleBin ? "recycleBin" : "item", hit.entry);
    }

    // Menu key and Shift+F10: at the selected icon, else in the corner
    function openMenuByKey(classic: bool): void {
        const it = root.selectedIds.length > 0 ? root.findLayoutItem(root.focusedId) : null;
        if (it)
            root.openMenuAt(it.x + root.cellW / 2, it.y + root.cellH / 2);
        else
            root.openContextMenu(8, 8, "desktop", null);
        root.menuClassic = classic;
    }

    function openContextMenu(xPos: real, yPos: real, targetType: string, entry: var): void {
        root.use();
        root.renamingId = "";
        root.menuX = xPos;
        root.menuY = yPos;
        root.menuTargetType = targetType;
        root.menuTargetEntry = entry;
        root.menuGridCol = Math.max(0, Math.floor((xPos - root.marginLeft) / root.cellW));
        root.menuGridRow = Math.max(0, Math.floor((yPos - root.marginTop) / root.cellH));
        root.menuClassic = false;
        if (root.services?.files && typeof root.services.files.checkClipboard === "function")
            root.services.files.checkClipboard();
        if (targetType === "item" && entry)
            root.services?.files?.loadOpenWith?.(String(entry.path ?? ""));
        root.menuOpen = true;
        root.menuShown(xPos, yPos);
    }

    signal menuShown(x: real, y: real)

    function closeMenu(): void {
        root.menuOpen = false;
    }

    function handleMenuAction(actionId: string): void {
        const target = root.menuTargetEntry;
        const col = root.menuGridCol;
        const row = root.menuGridRow;
        const fs = root.services?.files;
        if (actionId === "more") {
            root.menuClassic = true;
            root.menuShown(root.menuX, root.menuY);
            return;
        }
        root.closeMenu();

        if (actionId === "view.large" && fs?.setViewOption) {
            fs.setViewOption("iconSize", "large", root.desk.key);
        } else if (actionId === "view.medium" && fs?.setViewOption) {
            fs.setViewOption("iconSize", "medium", root.desk.key);
        } else if (actionId === "view.small" && fs?.setViewOption) {
            fs.setViewOption("iconSize", "small", root.desk.key);
        } else if (actionId === "view.autoArrange" && fs?.setViewOption) {
            fs.setViewOption("autoArrange", !root.autoArrange, root.desk.key);
        } else if (actionId === "view.alignGrid" && fs?.setViewOption) {
            fs.setViewOption("alignToGrid", !root.alignToGrid, root.desk.key);
        } else if (actionId === "view.showIcons" && fs?.setViewOption) {
            fs.setViewOption("showIcons", !root.showIcons, root.desk.key);
        } else if (actionId.startsWith("view.on.") && fs?.setViewOption) {
            fs.setViewOption("iconsOn", actionId.slice(8));
        } else if (actionId === "view.alike" && fs?.setViewOption) {
            fs.setViewOption("perScreen", !fs.perScreen);
        } else if (actionId.startsWith("sort.") && fs?.setSort) {
            fs.setSort(actionId.slice(5), root.desk.key, root.desk.main);
        } else if (actionId === "refresh" && fs?.refresh) {
            fs.refresh();
        } else if (actionId === "paste" && fs?.pasteItems) {
            fs.pasteItems(col, row, root.spot());
        } else if (actionId === "undo") {
            fs?.undo();
        } else if (actionId === "eject" && target) {
            root.services.devices.eject(target.driveId);
        } else if (actionId === "emptyTrash") {
            root.emptyAsked = true;
            fs?.askEmptyTrash();
        } else if (actionId === "pasteLinks") {
            fs?.pasteLinks(root.spot());
        } else if (actionId === "new.shortcut") {
            root.shortcutPrompt = { col: col, row: row };
        } else if (actionId.startsWith("new.template.")) {
            fs?.createNew("template", actionId.slice(13), col, row, root.spot());
        } else if (actionId.startsWith("new.")) {
            fs?.createNew(actionId.slice(4), "", col, row, root.spot());
        } else if (actionId === "cut") {
            root.cutSelected();
        } else if (actionId === "share") {
            if (root.services?.near && !root.services.near.shut)
                root.services.near.openSend(root.selectedFilePaths());
            else
                fs?.shareItems(root.selectedFilePaths());
        } else if (actionId === "copyPath") {
            fs?.copyAsPath(root.selectedFilePaths());
        } else if (actionId === "link") {
            fs?.linkItems(root.selectedFilePaths(), root.spot());
        } else if (actionId === "properties") {
            root.showSelectedProperties();
        } else if (actionId.startsWith("compress.")) {
            fs?.compressItems(actionId.slice(9), root.selectedFilePaths(), root.spot());
        } else if (actionId === "openWith.choose" && target) {
            root.chooserPath = String(target.path ?? "");
        } else if (actionId.startsWith("openWith.") && target) {
            fs?.openWithApp(String(target.path ?? ""), actionId.slice(9), false);
        } else if (actionId === "displaySettings") {
            if (root.bus)
                root.bus.emit("desktop.displaySettings", root.screenName, null);
            if (root.services?.session && typeof root.services.session.openSettings === "function")
                root.services.session.openSettings("display");
        } else if (actionId === "editDesktop") {
            root.services?.widgets?.engine?.arrange(true);
        } else if (actionId === "personalize") {
            if (root.bus)
                root.bus.emit("desktop.personalize", root.screenName, null);
            if (root.services?.session && typeof root.services.session.openSettings === "function")
                root.services.session.openSettings("appearance");
        } else if (actionId === "openTerminal") {
            if (fs && typeof fs.openTerminal === "function")
                fs.openTerminal(root.desktopPath);
            else if (root.services?.session && typeof root.services.session.execApp === "function")
                root.services.session.execApp("terminal");
        } else if (actionId === "openTerminalTarget" && target) {
            if (fs && typeof fs.openTerminal === "function")
                fs.openTerminal(String(target.path ?? ""));
        } else if (actionId === "open" && target) {
            for (const it of root.laidOutItems.filter(i => root.isSelected(i.id)))
                root.openEntry(it.entry);
        } else if (actionId === "copy") {
            root.copySelected();
        } else if (actionId === "rename" && target && !target.isRecycleBin) {
            root.selectedIds = [String(target.id ?? "")];
            root.focusedId = String(target.id ?? "");
            root.renamingId = String(target.id ?? "");
        } else if (actionId === "trash") {
            root.trashSelected();
        }
    }

    // ── Drag and drop: the one of the compositor, so it goes to every screen and program ──

    function beginDrag(id: string, px: real, py: real): void {
        if (!root.files || root.files.drag)
            return;
        root.use();
        root.closeMenu();
        if (!root.isSelected(id)) {
            root.selectedIds = [id];
            root.focusedId = id;
        }
        const lead = root.findLayoutItem(id);
        const items = [lead].concat(root.laidOutItems.filter(it => it.id !== id && root.isSelected(it.id)));
        root.files.drag = {
            items: items,
            ids: items.map(it => it.id),
            // Not the bin, This PC and drives: those only move about the desktop
            paths: items.filter(it => !it.entry.isRecycleBin && !it.entry.isPc && !it.entry.isDrive).map(it => String(it.entry.path)),
            grabX: px - lead.x,
            grabY: py - lead.y
        };
        const mine = root.files.drag;
        root.files.lastDrag = mine;
        dragPicture.flying = false;
        const ready = dragPicture.grabToImage(picture => {
            if (root.files?.drag !== mine) // let go meanwhile
                return;
            const data = ({ "application/x-muda-icons": mine.ids.length.toString() });
            if (mine.paths.length > 0)
                data["text/uri-list"] = mine.paths.map(p => "file://" + p.split("/").map(encodeURIComponent).join("/")).join("\r\n");
            dragPicture.Drag.mimeData = data;
            dragPicture.Drag.imageSource = picture.url;
            dragPicture.Drag.hotSpot = Qt.point(mine.grabX, mine.grabY);
            dragPicture.Drag.supportedActions = mine.paths.length > 0 ? Qt.MoveAction | Qt.CopyAction | Qt.LinkAction : Qt.MoveAction;
            dragPicture.Drag.active = true; // starts when the picture is loaded, ends in endDrag()
        }, Qt.size(dragPicture.width, dragPicture.height));
        if (!ready)
            root.files.drag = null;
    }

    // Icons of this desktop, or null for files of another program
    function ownDrag(event: var): var {
        return event.formats.includes("application/x-muda-icons") ? root.files.lastDrag : null;
    }

    function endDrag(): void {
        dragPicture.Drag.active = false;
        if (root.files)
            root.files.drag = null;
    }

    // The Recycle Bin takes icons of the desktop, a folder takes all files
    function takerAt(px: real, py: real, own: var): var {
        const it = root.showIcons ? root.laidOutItems.find(i => px >= i.x && px < i.x + root.cellW && py >= i.y && py < i.y + root.cellH) : null;
        if (!it || own?.ids.includes(it.id) || (own && own.paths.length < own.ids.length))
            return null;
        return (it.entry.isRecycleBin ? Boolean(own) : it.entry.isDir && !it.entry.isPc && !it.entry.isDrive) ? it : null;
    }

    function dropAction(event: var): int {
        // From another program nobody tells which keys are held; "copy" is what it says without any
        return root.ownDrag(event) ? event.proposedAction : Qt.CopyAction;
    }

    function dropped(event: var): void {
        const own = root.ownDrag(event);
        const taker = root.takerAt(event.x, event.y, own);
        root.dropId = "";
        root.use();
        const verb = event.proposedAction === Qt.LinkAction ? "link" : event.proposedAction === Qt.MoveAction ? "move" : own || !(event.supportedActions & Qt.MoveAction) ? "copy" : "auto"; // a program that only lends its files keeps them
        const folder = taker && !taker.entry.isRecycleBin ? String(taker.entry.path) : "";
        const at = Object.assign({
            col: Math.max(0, Math.floor((event.x - root.marginLeft) / root.cellW)),
            row: Math.max(0, Math.floor((event.y - root.marginTop) / root.cellH))
        }, root.spot());
        event.accept(root.dropAction(event));
        if (!own) {
            const from = String(event.getDataAsString("text/uri-list")).split(/\r?\n/).filter(l => l.startsWith("file:"));
            root.files.dropFiles(verb, from, folder, at);
        } else if (taker?.entry.isRecycleBin) {
            root.files.trashItems(own.paths);
        } else if (own.paths.length > 0 && (folder !== "" || verb !== "move")) {
            root.files.dropFiles(verb, own.paths, folder, at);
        } else if (root.showIconsOnThisScreen) {
            root.files.savePositions(Icons.drop(own.items, event.x - own.grabX, event.y - own.grabY, root.desk, root.desks, root.laid, root.savedPositions, root.iconsOn));
            root.selectedIds = own.ids;
            root.focusedId = own.ids[0];
        }
    }

    function moveFocusByArrow(dx: int, dy: int): void {
        if (root.laidOutItems.length === 0)
            return;
        const cur = root.findLayoutItem(root.focusedId) || root.laidOutItems[0];
        let best = null;
        let bestScore = 1e12;
        for (let i = 0; i < root.laidOutItems.length; i++) {
            const cand = root.laidOutItems[i];
            if (cand.id === cur.id)
                continue;
            const vx = cand.x - cur.x;
            const vy = cand.y - cur.y;
            if (dx > 0 && vx <= 0)
                continue;
            if (dx < 0 && vx >= 0)
                continue;
            if (dy > 0 && vy <= 0)
                continue;
            if (dy < 0 && vy >= 0)
                continue;
            const primary = dx !== 0 ? Math.abs(vx) : Math.abs(vy);
            const secondary = dx !== 0 ? Math.abs(vy) : Math.abs(vx);
            const score = primary + secondary * 3;
            if (score < bestScore) {
                bestScore = score;
                best = cand;
            }
        }
        const chosen = best || cur;
        root.selectedIds = [chosen.id];
        root.focusedId = chosen.id;
    }

    // Main desktop canvas window (WlrLayer.Bottom: above wallpaper, below normal windows and taskbar)
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: desktopWin

        property bool handedOver: true // programs that open with the session come first
        property real restX: -1
        property real restY: -1
        property var known: [] // windows whose place is known

        screen: root.screen
        visible: root.committed
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-proto-desktop-windows"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.exclusiveZone: 0
        WlrLayershell.keyboardFocus: desktopWin.handedOver ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand

        // While the desktop holds the keyboard (at the start Qt does not even know that it does),
        // Hyprland gives a window that opens none: hand it over,
        // and take none until the mouse moves here, or the pointer resting above the desktop brings it back
        Connections {
            target: root.services?.wm ?? null

            function onToplevelsChanged(): void {
                const wm = root.services.wm;
                const before = desktopWin.known;
                desktopWin.known = wm.toplevels.filter(t => t.monitor !== "").map(t => t.address);
                if (!desktopFocusScope.Window.active && wm.toplevels.some(t => t.activated))
                    return;
                const fresh = wm.toplevels.find(t => !before.includes(t.address) && !t.isMinimized && t.monitor === root.screenName && t.workspaceId === wm.activeWorkspaceId);
                if (fresh) {
                    desktopWin.handedOver = true;
                    next.address = fresh.address;
                    next.restart();
                }
            }
        }

        // First this layer and that of the widgets let go: Hyprland takes the window for focused already and moves no
        // keyboard while one of them has it
        Timer {
            id: next

            property string address: ""

            interval: 60
            onTriggered: root.services.wm.focusWindow(next.address)
        }

        FocusScope {
            id: desktopFocusScope

            anchors.fill: parent
            onActiveFocusChanged: root.desktopFocused = activeFocus

            HoverHandler {
                // Announced again at the same place is not moved
                onPointChanged: {
                    if (hovered && (point.position.x !== desktopWin.restX || point.position.y !== desktopWin.restY)) {
                        const rests = desktopWin.restX < 0; // it lay here when the shell started
                        desktopWin.restX = point.position.x;
                        desktopWin.restY = point.position.y;
                        if (!rests)
                            desktopWin.handedOver = false;
                    }
                }
            }

            onWidthChanged: root.files?.setCanvas?.(root.screenName, width, height)
            onHeightChanged: root.files?.setCanvas?.(root.screenName, width, height)

            DropArea {
                anchors.fill: parent
                enabled: root.files !== null

                onEntered: drag => {
                    if (root.ownDrag(drag) || (drag.hasUrls && drag.urls.some(u => String(u).startsWith("file:"))))
                        drag.accept(root.dropAction(drag));
                    else
                        drag.accepted = false;
                }
                onPositionChanged: drag => {
                    root.dropId = root.takerAt(drag.x, drag.y, root.ownDrag(drag))?.id ?? "";
                    drag.accept(root.dropAction(drag));
                }
                onExited: root.dropId = ""
                onDropped: drop => root.dropped(drop)
            }

            Keys.onPressed: event => {
                if (root.renamingId !== "")
                    return;
                if (event.key === Qt.Key_F2) {
                    root.beginRenameSelected();
                } else if (event.key === Qt.Key_Delete) {
                    root.trashSelected();
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.AltModifier)) {
                    if (root.selectedIds.length === 1) {
                        const it = root.findLayoutItem(root.selectedIds[0]);
                        if (it)
                            root.openEntry(it.entry);
                    }
                } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                    root.openMenuByKey(event.key === Qt.Key_F10);
                } else if ([Qt.Key_2, Qt.Key_3, Qt.Key_4, Qt.Key_At, Qt.Key_QuoteDbl, Qt.Key_NumberSign, Qt.Key_Dollar].includes(event.key)
                    && (event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier)) {
                    const size = [Qt.Key_2, Qt.Key_At, Qt.Key_QuoteDbl].includes(event.key) ? "large" : ([Qt.Key_4, Qt.Key_Dollar].includes(event.key) ? "small" : "medium");
                    root.services?.files?.setViewOption("iconSize", size, root.desk.key);
                } else if (event.key === Qt.Key_Z && event.modifiers === Qt.ControlModifier) {
                    root.services?.files?.undo();
                } else if (event.key === Qt.Key_X && (event.modifiers & Qt.ControlModifier)) {
                    root.cutSelected();
                } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier)) {
                    if (root.selectedFilePaths().length > 0)
                        root.services?.files?.copyAsPath(root.selectedFilePaths());
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.AltModifier)) {
                    root.showSelectedProperties();
                } else if (event.key === Qt.Key_F5) {
                    if (root.services?.files && typeof root.services.files.refresh === "function")
                        root.services.files.refresh();
                } else if (event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
                    root.selectedIds = root.laidOutItems.map(it => it.id);
                } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
                    root.copySelected();
                } else if (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier)) {
                    if (root.canPaste && root.services?.files && typeof root.services.files.pasteItems === "function")
                        root.services.files.pasteItems(-1, -1, root.spot());
                } else if (event.key === Qt.Key_Escape) {
                    root.closeMenu();
                    root.clearSelection();
                } else if (event.key === Qt.Key_Down) {
                    root.moveFocusByArrow(0, 1);
                } else if (event.key === Qt.Key_Up) {
                    root.moveFocusByArrow(0, -1);
                } else if (event.key === Qt.Key_Right) {
                    root.moveFocusByArrow(1, 0);
                } else if (event.key === Qt.Key_Left) {
                    root.moveFocusByArrow(-1, 0);
                } else {
                    return;
                }
                event.accepted = true;
            }

            // Background MouseArea: empty-desktop click, rubber-band marquee select, and right-click menu
            MouseArea {
                id: canvasMouse

                property bool marqueeActive: false
                property real startX: 0
                property real startY: 0
                property real curX: 0
                property real curY: 0

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                onPressed: mouse => {
                    desktopFocusScope.forceActiveFocus();
                    root.use();
                    if (mouse.button === Qt.RightButton) {
                        root.clearSelection();
                        root.openContextMenu(mouse.x, mouse.y, "desktop", null);
                        return;
                    }
                    if (mouse.button === Qt.LeftButton) {
                        root.closeMenu();
                        if (root.renamingId !== "")
                            root.renamingId = "";
                        root.clearSelection();
                        startX = mouse.x;
                        startY = mouse.y;
                        curX = mouse.x;
                        curY = mouse.y;
                        marqueeActive = false;
                    }
                }

                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton))
                        return;
                    curX = mouse.x;
                    curY = mouse.y;
                    if (!marqueeActive && ((curX - startX) * (curX - startX) + (curY - startY) * (curY - startY)) >= 25)
                        marqueeActive = true;
                    if (marqueeActive && root.showIcons && root.showIconsOnThisScreen) {
                        const x1 = Math.min(startX, curX);
                        const y1 = Math.min(startY, curY);
                        const x2 = Math.max(startX, curX);
                        const y2 = Math.max(startY, curY);
                        const hits = [];
                        for (let i = 0; i < root.laidOutItems.length; i++) {
                            const it = root.laidOutItems[i];
                            const hit = !(it.x + root.cellW < x1 || it.x > x2 || it.y + root.cellH < y1 || it.y > y2);
                            if (hit)
                                hits.push(it.id);
                        }
                        root.selectedIds = hits;
                        if (hits.length > 0)
                            root.focusedId = hits[0];
                    }
                }

                onReleased: mouse => {
                    if (mouse.button === Qt.LeftButton)
                        marqueeActive = false;
                }
            }

            // Icon tiles layer (primary screen, hidden cleanly when Show desktop icons is off)
            Item {
                id: iconsLayer

                anchors.fill: parent
                visible: root.showIcons && root.showIconsOnThisScreen

                Repeater {
                    model: root.laidOutItems

                    DesktopIconTile {
                        id: iconTile

                        required property var modelData

                        x: Math.round(modelData.x)
                        y: Math.round(modelData.y)
                        entry: modelData.entry
                        services: root.services
                        skin: root.tileSkin
                        iconPx: root.iconPx
                        tileWidth: root.cellW
                        tileHeight: root.cellH
                        selected: root.isSelected(String(modelData.id))
                        focused: root.desktopFocused && root.focusedId === String(modelData.id)
                        renaming: root.renamingId === String(modelData.id)
                        dropHighlight: root.dropId === String(modelData.id)
                        dragging: Boolean(root.files?.drag?.ids.includes(String(modelData.id)))
                            || (root.services?.files?.cutPaths ?? []).includes(String(modelData.entry?.path ?? ""))

                        onClickedTile: modifiers => root.selectTile(String(modelData.id), modifiers)
                        onActivatedTile: root.openEntry(modelData.entry)

                        onContextMenuRequested: (cx, cy) => {
                            const id = String(modelData.id);
                            if (!root.isSelected(id)) {
                                root.selectedIds = [id];
                                root.focusedId = id;
                            }
                            const kind = modelData.entry?.isPc ? "pc" : modelData.entry?.isDrive ? "drive" : modelData.entry?.isRecycleBin ? "recycleBin" : "item";
                            root.openContextMenu(cx, cy, kind, modelData.entry);
                        }

                        onDragStarted: (cx, cy) => root.beginDrag(String(modelData.id), cx, cy)
                        // When the drag takes off, Qt lets the button go here by itself: that is not the end
                        onDragEnded: if (!dragPicture.flying) root.endDrag()
                        onCommitRename: newName => root.commitRenameFor(modelData.entry, newName)
                        onCancelRename: root.renamingId = ""
                    }
                }
            }

            // Windows 11 translucent blue marquee selection rectangle
            Rectangle {
                visible: canvasMouse.marqueeActive
                x: Math.round(Math.min(canvasMouse.startX, canvasMouse.curX))
                y: Math.round(Math.min(canvasMouse.startY, canvasMouse.curY))
                width: Math.round(Math.abs(canvasMouse.curX - canvasMouse.startX))
                height: Math.round(Math.abs(canvasMouse.curY - canvasMouse.startY))
                color: ColorUtils.applyAlpha(root.mark, 0.28)
                border {
                    width: 1
                    color: root.mark
                }
            }

            // Picture under the pointer while dragging: the held icon, two more behind it and how many there are
            Item {
                id: dragPicture

                property bool flying: false
                readonly property var shown: (root.files?.drag?.items ?? []).slice(0, 3)

                x: -2 * width
                width: root.cellW + 16
                height: root.cellH + 16
                Drag.dragType: Drag.Automatic
                Drag.proposedAction: Qt.MoveAction
                Drag.onDragStarted: flying = true
                Drag.onDragFinished: root.endDrag()

                Repeater {
                    model: dragPicture.shown

                    DesktopIconTile {
                        required property var modelData
                        required property int index

                        x: index * 6
                        y: index * 6
                        z: -index
                        entry: index === 0 ? modelData.entry : Object.assign({}, modelData.entry, { displayName: "" })
                        services: root.services
                        skin: root.tileSkin
                        iconPx: root.iconPx
                        tileWidth: root.cellW
                        tileHeight: root.cellH
                        selected: false
                        focused: false
                        renaming: false
                        dropHighlight: false
                        dragging: false
                        opacity: 0.8 - index * 0.2
                    }
                }

                Rectangle {
                    visible: (root.files?.drag?.items.length ?? 0) > 1
                    x: (root.cellW - width) / 2
                    y: 6 + (root.iconPx - height) / 2
                    width: Math.max(height, countText.implicitWidth + 10)
                    height: 22
                    color: Looks.colors.accent
                    border.width: 1
                    border.color: "#FFFFFF"

                    Text {
                        id: countText

                        anchors.centerIn: parent
                        text: String(root.files?.drag?.items.length ?? "")
                        font.family: Looks.font.family.ui
                        font.pixelSize: 12
                        color: Looks.colors.accentFg
                    }
                }
            }

            // Pasting progress pill (only mounted while paste runs apart from main queue: zero cost at rest)
            Loader {
                active: root.pasting && root.inUse
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: root.noticeText !== "" ? 60 : 16
                }

                sourceComponent: Rectangle {
                    width: Math.max(220, pasteLabel.implicitWidth + 40)
                    height: 44
                    radius: 8
                    color: Looks.colors.bg1Base
                    border {
                        width: 1
                        color: Looks.colors.bg0Border
                    }

                    Text {
                        id: pasteLabel

                        anchors {
                            top: parent.top
                            topMargin: 8
                            horizontalCenter: parent.horizontalCenter
                        }
                        text: root.services?.files?.longTask === "compress" ? root.tr("Compressing items") : root.tr("Copying items to Desktop")
                        textFormat: Text.PlainText
                        font {
                            family: Looks.font.family.ui
                            pixelSize: 13
                        }
                        color: Looks.colors.fg
                    }

                    WIndeterminateProgressBar {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 14
                            rightMargin: 14
                            bottomMargin: 8
                        }
                        implicitHeight: 3
                    }
                }
            }

            // Inline non-destructive warning pill (only shown on error, click to dismiss)
            Rectangle {
                visible: root.noticeText !== ""
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: 16
                }
                width: Math.min(parent.width - 32, noticeLabel.implicitWidth + 32)
                height: 36
                radius: 8
                color: Looks.colors.bg1Base
                border {
                    width: 1
                    color: Looks.colors.bg0Border
                }

                Text {
                    id: noticeLabel

                    anchors.centerIn: parent
                    text: root.noticeText
                    textFormat: Text.PlainText
                    font {
                        family: Looks.font.family.ui
                        pixelSize: 14
                    }
                    color: Looks.colors.fg
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.noticeText = ""
                }
            }
        }
    }

    // Overlay inline rename input: loaded ONLY while renaming an existing tile (zero cost at rest).
    // Uses WlrLayer.Overlay + Exclusive keyboard focus so typing works immediately after New->Folder or Right-click->Rename.
    Loader {
        id: renameOverlayLoader

        active: root.committed && root.showIconsOnThisScreen && root.renamingItem !== null
        sourceComponent: RenameOverlayWindow {}
    }

    // qmllint disable uncreatable-type
    component RenameOverlayWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: renameWin

        readonly property var targetItem: root.renamingItem
        readonly property string rawName: String(targetItem?.entry?.name ?? "")
        readonly property bool isDir: Boolean(targetItem?.entry?.isDir)
        readonly property real boxW: Math.max(root.cellW + 24, 108)
        readonly property real boxX: Math.max(4, Math.min(Math.round((targetItem?.x ?? 4) + (root.cellW - boxW) / 2), Math.max(4, renameWin.width - boxW - 4)))
        readonly property real boxY: Math.max(4, Math.round((targetItem?.y ?? 4) + (root.iconPx >= 96 ? 8 : 6) + root.iconPx + 2))

        screen: root.screen
        visible: root.committed && root.renamingItem !== null
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-proto-desktop-menu-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: renameWin.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        FocusScope {
            anchors.fill: parent
            focus: renameWin.visible

            // Click outside the rename box commits the rename
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (!renameInput.handled) {
                        renameInput.handled = true;
                        root.commitRenameFor(renameWin.targetItem?.entry, renameInput.text);
                    }
                }
            }

            Rectangle {
                x: renameWin.boxX
                y: renameWin.boxY
                width: renameWin.boxW
                height: 26
                radius: 4
                color: Looks.tinted(Looks.dark ? "#2C2C2C" : "#F9F9F9")
                border {
                    width: 1
                    color: Looks.dark ? "#5A5A5A" : "#C8C8C8"
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 2
                    radius: 1
                    color: Looks.colors.accent
                }

                TextInput {
                    id: renameInput

                    property bool handled: false

                    anchors {
                        fill: parent
                        leftMargin: 6
                        rightMargin: 6
                        bottomMargin: 2
                    }
                    focus: true
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    clip: true
                    text: renameWin.rawName
                    color: Looks.colors.fg
                    selectionColor: Looks.colors.selection
                    selectedTextColor: Looks.colors.selectionFg
                    font {
                        family: Looks.font.family.ui
                        pixelSize: 12
                    }

                    Component.onCompleted: {
                        forceActiveFocus();
                        const n = renameWin.rawName;
                        const dot = renameWin.isDir ? -1 : n.lastIndexOf(".");
                        if (dot > 0)
                            select(0, dot);
                        else
                            selectAll();
                    }

                    onAccepted: {
                        if (handled)
                            return;
                        handled = true;
                        root.commitRenameFor(renameWin.targetItem?.entry, text);
                    }

                    Keys.onEscapePressed: event => {
                        handled = true;
                        event.accepted = true;
                        root.renamingId = "";
                    }
                }
            }
        }
    }

    // Overlay context menu window: loaded ONLY while menuOpen is true (zero cost at rest).
    Loader {
        id: menuLoader

        property bool fading: false

        active: root.committed && (root.menuOpen || fading)
        sourceComponent: ContextMenuWindow {}
        onLoaded: fading = true
    }

    Loader {
        active: root.committed && root.chooserPath !== ""
        sourceComponent: AppChooser {
            screen: root.screen
            services: root.services
            path: root.chooserPath
            onDone: root.chooserPath = ""
        }
    }

    Loader {
        active: root.committed && root.shortcutPrompt !== null
        sourceComponent: ShortcutDialog {
            screen: root.screen
            services: root.services
            onDone: target => {
                const at = root.shortcutPrompt;
                root.shortcutPrompt = null;
                if (target !== "")
                    root.services?.files?.createNew("shortcut", target, at.col, at.row, root.spot());
            }
        }
    }

    Loader {
        active: root.committed && root.emptyPrompt !== null
        sourceComponent: DesktopDialog {
            readonly property int count: root.emptyPrompt?.count ?? 0

            function answer(yes: bool): void {
                const token = String(root.emptyPrompt?.token ?? "");
                // "Yes" stays asked for: the bin may have changed, then the question comes again
                root.emptyAsked = yes;
                root.emptyPrompt = null;
                if (yes)
                    root.services?.files?.emptyTrash(token);
            }

            screen: root.screen
            services: root.services
            title: count === 1 ? root.tr("Delete File") : root.tr("Delete Multiple Items")
            onDismissed: answer(false)
            actions: [
                { label: root.tr("Yes"), primary: true, run: () => answer(true) },
                { label: root.tr("No"), run: () => answer(false) }
            ]

            Text {
                width: parent.width
                text: root.emptyPrompt?.count === 1 ? root.tr("Are you sure you want to permanently delete this file?")
                    : root.tr("Are you sure you want to permanently delete these %1 items?").arg(root.emptyPrompt?.count ?? 0)
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                font.family: Looks.font.family.ui
                font.pixelSize: 14
                color: Looks.colors.fg
            }
        }
    }

    // Overlay trust confirmation for non-executable .desktop shortcuts (loaded ONLY when triggered).
    Loader {
        id: trustPromptLoader

        active: root.committed && root.trustPrompt !== null
        sourceComponent: TrustShortcutWindow {}
    }

    // qmllint disable uncreatable-type
    component TrustShortcutWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: trustWin

        screen: root.screen
        visible: root.committed && root.trustPrompt !== null
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-proto-desktop-menu-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: trustWin.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        FocusScope {
            anchors.fill: parent
            focus: trustWin.visible

            Keys.onEscapePressed: event => {
                event.accepted = true;
                root.trustPrompt = null;
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.trustPrompt = null
            }

            WRectangularShadow {
                target: trustDialog
            }

            Rectangle {
                id: trustDialog

                anchors.centerIn: parent
                width: Math.min(440, parent.width - 32)
                height: trustCol.implicitHeight + 36
                radius: 8
                color: Looks.tinted(Looks.dark ? "#2C2C2C" : "#F9F9F9")
                border {
                    width: 1
                    color: Looks.dark ? "#424242" : "#DCDCDC"
                }

                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: trustCol

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 18
                    }
                    spacing: 10

                    Text {
                        width: parent.width
                        text: root.tr("Untrusted application shortcut")
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        font {
                            family: Looks.font.family.ui
                            pixelSize: 16
                            weight: Font.DemiBold
                        }
                        color: Looks.colors.fg
                    }

                    Text {
                        width: parent.width
                        text: root.tr("This shortcut is not marked executable. Review its file name and command before launching.")
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        font {
                            family: Looks.font.family.ui
                            pixelSize: 14
                        }
                        lineHeight: 20
                        lineHeightMode: Text.FixedHeight
                        color: Looks.colors.fg1
                    }

                    Rectangle {
                        width: parent.width
                        height: metaCol.implicitHeight + 16
                        radius: 4
                        color: Looks.tinted(Looks.dark ? "#202020" : "#EFEFEF")
                        border {
                            width: 1
                            color: Looks.dark ? "#3A3A3A" : "#DCDCDC"
                        }

                        Column {
                            id: metaCol

                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: 8
                            }
                            spacing: 4

                            Text {
                                width: parent.width
                                text: root.tr("File: %1").arg(String(root.trustPrompt?.name ?? ""))
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font {
                                    family: Looks.font.family.ui
                                    pixelSize: 12
                                    weight: Font.DemiBold
                                }
                                color: Looks.colors.fg
                            }

                            Text {
                                visible: text !== ""
                                width: parent.width
                                text: root.trustPrompt?.workDir ? root.tr("Runs in folder: %1").arg(String(root.trustPrompt.workDir)) : ""
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                font {
                                    family: Looks.font.family.ui
                                    pixelSize: 12
                                    weight: Font.DemiBold
                                }
                                color: Looks.colors.fg
                            }

                            Flickable {
                                id: execFlick

                                ScrollBar.vertical: ScrollBar {
                                    policy: execFlick.contentHeight > execFlick.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                                }
                                width: parent.width
                                height: Math.min(140, Math.max(20, execPreviewText.implicitHeight))
                                contentWidth: width
                                contentHeight: execPreviewText.implicitHeight
                                clip: true
                                interactive: contentHeight > height
                                boundsBehavior: Flickable.StopAtBounds

                                Text {
                                    id: execPreviewText

                                    width: parent.width - 14
                                    text: root.tr("Command: %1").arg(String(root.trustPrompt?.execPreview || root.tr("(none)")))
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WrapAnywhere
                                    font {
                                        family: Looks.font.family.ui
                                        pixelSize: 12
                                    }
                                    color: Looks.colors.subfg
                                }
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 8

                        TrustBtn {
                            label: root.tr("Cancel")
                            primary: false
                            onClicked: root.trustPrompt = null
                        }

                        TrustBtn {
                            label: root.tr("Open as text")
                            primary: false
                            onClicked: {
                                const p = String(root.trustPrompt?.path ?? "");
                                root.trustPrompt = null;
                                if (p !== "" && root.services?.files?.openAsText)
                                    root.services.files.openAsText(p);
                            }
                        }

                        TrustBtn {
                            label: root.tr("Trust and launch")
                            primary: true
                            onClicked: {
                                const p = String(root.trustPrompt?.path ?? "");
                                const ex = String(root.trustPrompt?.execPreview ?? "");
                                const sha = String(root.trustPrompt?.sha256 ?? "");
                                root.trustPrompt = null;
                                if (p !== "" && ex !== "" && sha !== "" && root.services?.files?.trustAndOpen)
                                    root.services.files.trustAndOpen(p, ex, sha);
                            }
                        }
                    }
                }
            }
        }
    }

    component TrustBtn: Rectangle {
        id: tBtn

        required property string label
        property bool primary: false
        signal clicked()

        width: tLbl.implicitWidth + 24
        height: 32
        radius: 4
        color: {
            if (tBtn.primary)
                return tMouse.pressed ? Looks.colors.accentActive : (tMouse.containsMouse ? Looks.colors.accentHover : Looks.colors.accent);
            return tMouse.pressed ? Looks.colors.bg2Active : (tMouse.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2Base);
        }
        border {
            width: tBtn.primary ? 0 : 1
            color: Looks.colors.bg2Border
        }

        Text {
            id: tLbl

            anchors.centerIn: parent
            text: tBtn.label
            textFormat: Text.PlainText
            font {
                family: Looks.font.family.ui
                pixelSize: 14
            }
            color: tBtn.primary ? Looks.colors.accentFg : Looks.colors.fg
        }

        MouseArea {
            id: tMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: tBtn.clicked()
        }
    }

    // qmllint disable uncreatable-type
    component ContextMenuWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: menuWin

        screen: root.screen
        visible: root.committed && root.menuOpen
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-proto-desktop-menu-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.menuOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        DesktopContextMenu {
            id: menu

            anchors.fill: parent
            services: root.services
            targetType: root.menuTargetType
            target: root.menuTargetEntry
            targetCount: root.selectedIds.length
            view: root.desk.view
            severalScreens: root.desks.length > 1
            classic: root.menuClassic || root.menuSkin !== null
            skin: root.menuSkin

            onTriggered: id => root.handleMenuAction(id)
            onOutside: (x, y, button) => {
                if (button === Qt.RightButton)
                    root.openMenuAt(x, y);
            }
            onOpenChanged: if (!open) root.menuOpen = false
            onClosed: menuLoader.fading = false
            Component.onCompleted: popup(root.menuX, root.menuY)
        }

        Connections {
            target: root

            function onMenuShown(x: real, y: real): void {
                menu.popup(x, y);
            }

            function onMenuOpenChanged(): void {
                if (!root.menuOpen)
                    menu.popdown();
            }
        }
    }
}
