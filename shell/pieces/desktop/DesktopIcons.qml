// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of the desktop, for every style: a style gives a DesktopSkin and draws nothing else.
// Here is what they do; what is seen: IconsCanvas, IconsMenu and the questions.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.pieces
import "places.js" as Icons
import "dragged.js" as Dragged

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    required property DesktopSkin skin
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property string surfaceNamespace: "muda-proto-desktop"
    readonly property bool visible: root.committed
    readonly property bool backingWindowVisible: canvas.visible && canvas.parent !== null

    readonly property var files: root.services.files
    readonly property string screenName: root.screen?.name ?? ""
    readonly property string mainName: String(root.services.displays?.main || (Quickshell.screens[0]?.name ?? ""))
    readonly property string iconsOn: root.tokens?.iconsOnAllScreens ? "same" : root.files.iconsOn
    readonly property var desks: JSON.parse(root.desksText)
    readonly property string desksText: {
        const known = root.services.displays?.list ?? [];
        const all = [...Quickshell.screens];
        const main = all.some(s => s.name === root.mainName) ? root.mainName : all[0]?.name;
        return JSON.stringify(all.map(s => {
            const key = String(known.find(k => k.name === s.name)?.key ?? s.name);
            const room = root.files.canvases[s.name];
            return { name: s.name, key, main: s.name === main, w: room?.w ?? s.width, h: room?.h ?? s.height - 48, view: root.files.view(key) };
        }));
    }
    readonly property var desk: root.desks.find(d => d.name === root.screenName) ?? ({ name: root.screenName, key: root.screenName, main: false, w: 0, h: 0, view: root.files.view(root.screenName) })
    readonly property bool holds: root.iconsOn !== "main" || root.desk.main
    readonly property bool shown: root.desk.view.showIcons && root.holds
    readonly property bool inUse: root.desks.some(d => d.name === root.files.activeScreen) ? root.files.activeScreen === root.screenName : root.desk.main
    readonly property var metrics: Icons.metrics(root.desk.view.iconSize)

    readonly property var place: ({ isDir: true, isRecycleBin: false, mtime: 0, typeGroup: "0-system", fallbackGlyph: "folder" })
    readonly property var driveEntries: !root.services.devices?.onDesktop ? [] : [].concat(...root.services.devices.drives.map(d => d.volumes.map(v => {
        const name = root.services.devices.title(v, d);
        return Object.assign({}, root.place, { id: `drive:${v.device}`, path: v.mount, name, displayName: name, isDrive: true, driveId: d.id, device: v.device, size: v.size, iconName: "drive-removable-media" });
    })))
    readonly property var pcEntries: !root.services.devices?.pcOnDesktop ? [] : [Object.assign({}, root.place, { id: "__this_pc__", path: "/", name: root.tr("This PC"), displayName: root.tr("This PC"), isPc: true, size: 0, iconName: "computer" })]
    readonly property var laid: !root.holds || !root.desks.some(d => d.view.showIcons) ? ({})
        : Icons.layout([...root.pcEntries, ...root.files.entries, ...root.driveEntries], root.files.positions, root.desks, root.iconsOn)
    readonly property var laidOutItems: root.shown ? root.laid[root.screenName] ?? [] : []

    property var selectedIds: []
    property string focusedId: ""
    property string renamingId: ""
    property string dropId: ""
    readonly property var renamingItem: root.renamingId !== "" ? root.itemOf(root.renamingId) : null
    readonly property var chosen: root.laidOutItems.filter(it => root.isSelected(it.id))
    readonly property var chosenPaths: root.chosen.filter(it => root.kindOf(it.entry) === "item").map(it => String(it.entry.path))

    property var menu: ({ x: 0, y: 0, kind: "desktop", entry: null })
    property bool menuOpen: false
    property bool menuClassic: false

    property string noticeText: ""
    property string missingPackage: ""
    onNoticeTextChanged: root.missingPackage = ""

    function pressNotice(): void {
        if (root.missingPackage !== "")
            root.services.apps.findInStore(root.missingPackage);
        root.noticeText = "";
    }

    property var trustPrompt: null
    readonly property var noShortcut: ({ path: "", name: "", execPreview: "", workDir: "", sha256: "" })
    property string chooserPath: ""
    property string fontPath: ""
    property var shortcutPrompt: null
    property bool emptyAsked: false
    property var emptyPrompt: null

    readonly property var deeds: ({
        size: v => root.files.setViewOption("iconSize", v, root.desk.key),
        flip: v => root.files.setViewOption(v, !root.desk.view[v], root.desk.key),
        on: v => root.files.setViewOption("iconsOn", v),
        alike: () => root.files.setViewOption("perScreen", !root.files.perScreen),
        sort: v => root.files.setSort(v, root.desk.key, root.desk.main),
        refresh: () => root.files.refresh(),
        undo: () => root.files.undo(),
        new: v => root.files.createNew(v, "", root.cell(root.menu).col, root.cell(root.menu).row, root.spot()),
        template: v => root.files.createNew("template", v, root.cell(root.menu).col, root.cell(root.menu).row, root.spot()),
        shortcut: () => root.shortcutPrompt = root.cell(root.menu),
        paste: () => root.files.pasteItems(root.cell(root.menu).col, root.cell(root.menu).row, root.spot()),
        pasteLinks: () => root.files.pasteLinks(root.spot()),
        displaySettings: () => root.services.session.openSettings("display"),
        personalize: () => root.services.session.openSettings("appearance"),
        editDesktop: () => root.services.widgets?.engine?.arrange(true),
        openTerminal: () => root.files.openTerminal(String(root.menu.entry?.path ?? root.files.desktopPath)),
        open: () => root.chosen.forEach(it => root.openEntry(it.entry)),
        chooseApp: () => root.chooserPath = String(root.menu.entry.path),
        openWith: v => root.files.openWithApp(String(root.menu.entry.path), v, false),
        cut: () => root.withPaths(paths => root.files.cutItems(paths)),
        copy: () => root.withPaths(paths => root.files.copyItems(paths)),
        copyPath: () => root.withPaths(paths => root.files.copyAsPath(paths)),
        link: () => root.withPaths(paths => root.files.linkItems(paths, root.spot())),
        compress: v => root.withPaths(paths => root.files.compressItems(v, paths, root.spot())),
        share: () => root.withPaths(paths => root.services.near && !root.services.near.shut ? root.services.near.openSend(paths) : root.files.shareItems(paths)),
        mail: () => root.withPaths(paths => root.files.mailItems(paths)),
        trash: () => root.withPaths(paths => {
            root.files.trashItems(paths);
            root.selectedIds = [];
        }),
        rename: () => root.beginRename(),
        properties: () => root.showProperties(),
        eject: () => root.services.devices.eject(root.menu.entry.driveId),
        formatDrive: () => root.services.disks.format(root.menu.entry.driveId),
        emptyTrash: () => {
            root.emptyAsked = true;
            root.files.askEmptyTrash();
        }
    })

    readonly property int ctrl: Qt.ControlModifier
    readonly property int shift: Qt.ShiftModifier
    readonly property var keys: [
        [[Qt.Key_F2], -1, () => root.act("rename")],
        [[Qt.Key_Delete], -1, () => root.act("trash")],
        [[Qt.Key_F5], -1, () => root.act("refresh")],
        [[Qt.Key_Return, Qt.Key_Enter], Qt.AltModifier, () => root.act("properties")],
        [[Qt.Key_Return, Qt.Key_Enter], 0, () => root.chosen.length === 1 && root.act("open")],
        [[Qt.Key_Menu], -1, () => root.openMenuByKey(false)],
        [[Qt.Key_F10], root.shift, () => root.openMenuByKey(true)],
        [[Qt.Key_2, Qt.Key_At, Qt.Key_QuoteDbl], root.ctrl | root.shift, () => root.act("size.large")],
        [[Qt.Key_3, Qt.Key_NumberSign], root.ctrl | root.shift, () => root.act("size.medium")],
        [[Qt.Key_4, Qt.Key_Dollar], root.ctrl | root.shift, () => root.act("size.small")],
        [[Qt.Key_Z], root.ctrl, () => root.act("undo")],
        [[Qt.Key_X], root.ctrl, () => root.act("cut")],
        [[Qt.Key_C], root.ctrl, () => root.act("copy")],
        [[Qt.Key_C], root.ctrl | root.shift, () => root.act("copyPath")],
        [[Qt.Key_V], root.ctrl, () => root.files.pasteItems(-1, -1, root.spot())],
        [[Qt.Key_A], root.ctrl, () => root.selectedIds = root.laidOutItems.map(it => it.id)],
        [[Qt.Key_Escape], -1, () => {
            root.closeMenu();
            root.clearSelection();
        }],
        [[Qt.Key_Down], -1, () => root.step(0, 1)],
        [[Qt.Key_Up], -1, () => root.step(0, -1)],
        [[Qt.Key_Right], -1, () => root.step(1, 0)],
        [[Qt.Key_Left], -1, () => root.step(-1, 0)]
    ]

    signal menuShown

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function use(): void {
        root.files.activeScreen = root.screenName;
    }

    function spot(): var {
        return { screen: root.desk.main || root.iconsOn !== "own" ? "" : root.desk.key, view: root.desk.key };
    }

    function cell(at: var): var {
        return {
            col: Math.max(0, Math.floor((at.x - Icons.MARGIN) / root.metrics.cellW)),
            row: Math.max(0, Math.floor((at.y - Icons.MARGIN) / root.metrics.cellH))
        };
    }

    function itemOf(id: string): var {
        return root.laidOutItems.find(it => it.id === id) ?? null;
    }

    function itemAt(x: real, y: real): var {
        return !root.shown ? null : root.laidOutItems.find(it => x >= it.x && x < it.x + root.metrics.cellW && y >= it.y && y < it.y + root.metrics.cellH) ?? null;
    }

    function kindOf(entry: var): string {
        return entry.isPc ? "pc" : entry.isDrive ? "drive" : entry.isRecycleBin ? "recycleBin" : "item";
    }

    function isSelected(id: string): bool {
        return root.selectedIds.includes(id);
    }

    function pick(id: string): void {
        root.selectedIds = [id];
        root.focusedId = id;
    }

    function selectTile(id: string, modifiers: int): void {
        root.use();
        root.noticeText = "";
        root.closeMenu();
        root.renamingId = "";
        const ids = root.laidOutItems.map(it => it.id);
        const ends = [ids.indexOf(root.focusedId), ids.indexOf(id)].sort((a, b) => a - b);
        if (modifiers & Qt.ControlModifier)
            root.selectedIds = root.isSelected(id) ? root.selectedIds.filter(i => i !== id) : [...root.selectedIds, id];
        else
            root.selectedIds = modifiers & Qt.ShiftModifier && ends[0] >= 0 ? ids.slice(ends[0], ends[1] + 1) : [id];
        root.focusedId = id;
        canvas.focusIcons();
    }

    function selectIn(area: rect): void {
        if (!root.shown)
            return;
        root.selectedIds = root.laidOutItems.filter(it => it.x + root.metrics.cellW >= area.x && it.x <= area.x + area.width
            && it.y + root.metrics.cellH >= area.y && it.y <= area.y + area.height).map(it => it.id);
        root.focusedId = root.selectedIds[0] ?? root.focusedId;
    }

    function clearSelection(): void {
        root.selectedIds = [];
        root.renamingId = "";
        root.noticeText = "";
    }

    function step(dx: int, dy: int): void {
        const from = root.itemOf(root.focusedId) ?? root.laidOutItems[0];
        if (!from)
            return;
        const ahead = it => (it.x - from.x) * dx + (it.y - from.y) * dy;
        const far = it => ahead(it) + 3 * Math.abs((it.x - from.x) * dy + (it.y - from.y) * dx);
        const next = root.laidOutItems.filter(it => ahead(it) > 0).reduce((best, it) => !best || far(it) < far(best) ? it : best, null);
        root.pick((next ?? from).id);
    }

    function key(key: int, modifiers: int): bool {
        if (root.renamingItem)
            return false;
        const held = modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier);
        const hit = root.keys.find(([keys, want]) => keys.includes(key) && (want === -1 || want === held));
        if (!hit)
            return false;
        const run = hit[2];
        run();
        return true;
    }

    function act(id: string): void {
        const dot = id.indexOf(".");
        const deed = root.deeds[dot < 0 ? id : id.slice(0, dot)];
        if (deed)
            deed(id.slice(dot + 1));
    }

    function withPaths(run: var): void {
        const paths = root.chosenPaths;
        if (paths.length > 0)
            run(paths);
    }

    function openEntry(entry: var): void {
        const open = ({
            pc: () => root.files.openComputer(),
            drive: () => root.services.devices.open(entry.device),
            recycleBin: () => root.files.openTrash(),
            item: () => root.files.openItem(String(entry.path))
        })[root.kindOf(entry)];
        open();
    }

    function beginRename(): void {
        if (root.chosen.length === 1 && root.chosenPaths.length === 1)
            root.renamingId = root.chosen[0].id;
    }

    function endRename(): void {
        root.renamingId = "";
        canvas.askWithNoButtonHeld();
    }

    function rename(name: string): void {
        const entry = root.renamingItem?.entry;
        const wanted = name.trim();
        root.endRename();
        if (entry && wanted !== "" && wanted !== String(entry.name ?? ""))
            root.files.renameItem(String(entry.path), wanted);
    }

    function showProperties(): void {
        const only = root.chosen.length === 1 ? root.kindOf(root.chosen[0].entry) : "";
        if (only === "pc")
            root.services.session.openSettings("about");
        else if (only === "recycleBin")
            root.files.showProperties(["trash:///"]);
        else
            root.withPaths(paths => root.files.showProperties(paths));
    }

    function openMenu(item: var, x: real, y: real): void {
        if (!item)
            root.clearSelection();
        else if (!root.isSelected(item.id))
            root.pick(item.id);
        root.use();
        root.renamingId = "";
        root.menu = { x, y, kind: item ? root.kindOf(item.entry) : "desktop", entry: item?.entry ?? null };
        root.menuClassic = false;
        root.files.checkClipboard();
        if (root.menu.kind === "item")
            root.files.loadOpenWith(String(item.entry.path));
        root.menuOpen = true;
        root.menuShown();
    }

    function openMenuByKey(classic: bool): void {
        const it = root.selectedIds.length > 0 ? root.itemOf(root.focusedId) : null;
        if (it)
            root.openMenu(it, it.x + root.metrics.cellW / 2, it.y + root.metrics.cellH / 2);
        else
            root.openMenu(null, 8, 8);
        root.menuClassic = classic;
    }

    function closeMenu(): void {
        root.menuOpen = false;
    }

    function beginDrag(id: string, x: real, y: real): void {
        if (root.files.drag)
            return;
        root.use();
        root.closeMenu();
        if (!root.isSelected(id))
            root.pick(id);
        const lead = root.itemOf(id);
        const items = [lead, ...root.chosen.filter(it => it.id !== id)];
        const drag = {
            items: items,
            ids: items.map(it => it.id),
            paths: items.filter(it => root.kindOf(it.entry) === "item").map(it => String(it.entry.path)),
            grabX: x - lead.x,
            grabY: y - lead.y
        };
        root.files.drag = drag;
        root.files.lastDrag = drag;
        if (!canvas.lift(drag))
            root.files.drag = null;
    }

    function endDrag(): void {
        canvas.land();
        root.files.drag = null;
    }

    function ownDrag(event: var): var {
        return event.formats.includes("application/x-muda-icons") ? root.files.lastDrag : null;
    }

    function takerAt(x: real, y: real, own: var): var {
        const it = root.itemAt(x, y);
        if (!it || own && (own.ids.includes(it.id) || own.paths.length < own.ids.length))
            return null;
        const kind = root.kindOf(it.entry);
        return kind === "recycleBin" && own || kind === "item" && it.entry.isDir ? it : null;
    }

    function dropAction(event: var): int {
        return root.ownDrag(event) ? event.proposedAction : Qt.CopyAction;
    }

    function dropped(event: var): void {
        const own = root.ownDrag(event);
        const taker = root.dropId !== "" ? root.itemOf(root.dropId) : null;
        const verb = event.proposedAction === Qt.LinkAction ? "link" : event.proposedAction === Qt.MoveAction ? "move" : own || !(event.supportedActions & Qt.MoveAction) ? "copy" : "auto";
        const bin = Boolean(taker?.entry.isRecycleBin);
        const folder = taker && !bin ? String(taker.entry.path) : "";
        const at = Object.assign(root.cell(event), root.spot());
        root.dropId = "";
        root.use();
        event.accept(root.dropAction(event));
        if (!own) {
            const from = Dragged.addresses(event).filter(a => a.startsWith("file:"));
            if (from.length > 0)
                root.files.dropFiles(verb, from, folder, at);
            else
                root.files.dropContent(Dragged.read(event, root.files.mostDropped), folder, at);
        } else if (bin) {
            root.files.trashItems(own.paths);
        } else if (own.paths.length > 0 && (folder !== "" || verb !== "move")) {
            root.files.dropFiles(verb, own.paths, folder, at);
        } else if (root.holds) {
            root.files.savePositions(Icons.drop(own.items, event.x - own.grabX, event.y - own.grabY, root.desk, root.desks, root.laid, root.files.positions, root.iconsOn));
            root.selectedIds = own.ids;
            root.focusedId = own.ids[0];
        }
    }

    function heardOfTrash(said: var): void {
        if (!root.emptyAsked)
            return;
        if (said?.token) {
            root.emptyPrompt = { count: Number(said.count), token: String(said.token), where: root.services.bins?.where(said.bins) ?? "" };
        } else {
            root.noticeText = String(said?.error ?? "");
            root.missingPackage = String(said?.missing ?? "");
            root.emptyAsked = Boolean(root.emptyPrompt);
        }
    }

    property bool counted: false

    function count(): void {
        if (root.counted || !root.committed)
            return;
        root.counted = true;
        root.files.activate();
    }

    Component.onCompleted: root.count()
    onCommittedChanged: root.count()
    Component.onDestruction: if (root.counted) root.files.deactivate()

    Timer {
        interval: 8000
        running: root.noticeText !== ""
        onTriggered: root.noticeText = ""
    }

    Connections {
        target: root.files

        function onActiveScreenChanged(): void {
            if (root.files.activeScreen === root.screenName)
                return;
            root.clearSelection();
            root.closeMenu();
        }

        function onPendingRenameIdChanged(): void {
            const id = root.files.pendingRenameId;
            if (id === "" || !root.inUse)
                return;
            if (!root.menuOpen) {
                root.pick(id);
                root.renamingId = id;
            }
            root.files.clearPendingRename();
        }

        function onActionFinished(action: string, ok: bool, data: var): void {
            if (["list", "check-clipboard"].includes(action))
                return;
            if (action === "trash-info" || action === "empty-trash" && data?.askAgain)
                return root.heardOfTrash(data);
            if (action === "empty-trash")
                root.emptyAsked = false;
            if (ok) {
                root.noticeText = "";
            } else if (!root.inUse) {
                return;
            } else if (action === "open" && data?.needsTrust) {
                root.noticeText = "";
                root.trustPrompt = {
                    path: String(data.path ?? ""),
                    name: String(data.name ?? ""),
                    execPreview: String(data.execPreview ?? ""),
                    workDir: String(data.workDir ?? ""),
                    sha256: String(data.sha256 ?? "")
                };
            } else if (action === "open" && data?.needsApp) {
                if (String(data.mime).startsWith("font/"))
                    root.fontPath = String(data.path);
                else
                    root.chooserPath = String(data.path);
            } else if (data?.error) {
                root.noticeText = String(data.error);
            }
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (isOpen && slot !== "desktop" && ["", root.screenName].includes(screenName))
                root.closeMenu();
        }
    }

    readonly property Item wallpaperRoom: root.services.wallpaper?.roomsByScreen?.[root.screenName] ?? null

    LazyLoader {
        id: ownWindow

        active: root.committed && !root.wallpaperRoom

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            screen: root.screen
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.exclusionMode: ExclusionMode.Normal
            WlrLayershell.exclusiveZone: 0
            WlrLayershell.keyboardFocus: canvas.keyboard
        }
    }

    IconsCanvas {
        id: canvas

        icons: root
        parent: root.wallpaperRoom ?? ownWindow.item?.contentItem ?? null
        anchors.fill: parent
        visible: root.committed
    }

    Loader {
        active: root.committed && root.renamingItem !== null
        sourceComponent: RenameField {
            screen: root.screen
            skin: root.skin
            item: root.renamingItem
            metrics: root.metrics
            onDone: name => root.rename(name)
            onDismissed: root.endRename()
        }
    }

    Loader {
        id: menuLoader

        property bool fading: false

        active: root.committed && (root.menuOpen || menuLoader.fading)
        onLoaded: menuLoader.fading = true
        sourceComponent: OverDesktop {
            id: menuWindow

            screen: root.screen
            visible: root.committed && root.menuOpen
            typing: root.menuOpen

            Backdrop {
                screen: root.screen
                bus: root.bus
                slot: "desktop-menu"
                wholeScreen: true
                open: menuWindow.visible
                onPressed: root.closeMenu()
            }

            IconsMenu {
                id: menu

                anchors.fill: parent
                services: root.services
                targetType: root.menu.kind
                target: root.menu.entry
                targetCount: root.selectedIds.length
                view: root.desk.view
                severalScreens: root.desks.length > 1
                classic: root.menuClassic || root.skin.oneList
                skin: root.skin
                onTriggered: id => {
                    if (id === "more") {
                        root.menuClassic = true;
                        root.menuShown();
                    } else {
                        root.closeMenu();
                        root.act(id);
                    }
                }
                onOutside: (x, y, button) => {
                    if (button === Qt.RightButton)
                        root.openMenu(root.itemAt(x, y), x, y);
                }
                onOpenChanged: if (!open) root.closeMenu()
                onClosed: menuLoader.fading = false
                Component.onCompleted: popup(root.menu.x, root.menu.y)
            }

            Connections {
                target: root

                function onMenuShown(): void {
                    menu.popup(root.menu.x, root.menu.y);
                }

                function onMenuOpenChanged(): void {
                    if (!root.menuOpen)
                        menu.popdown();
                }
            }
        }
    }

    Loader {
        active: root.committed && root.chooserPath !== ""
        sourceComponent: AppChooser {
            screen: root.screen
            services: root.services
            skin: root.skin
            path: root.chooserPath
            onDone: root.chooserPath = ""
        }
    }

    Loader {
        active: root.committed && root.fontPath !== ""
        sourceComponent: FontLook {
            screen: root.screen
            services: root.services
            skin: root.skin
            path: root.fontPath
            onDone: root.fontPath = ""
        }
    }

    Loader {
        active: root.committed && root.shortcutPrompt !== null
        sourceComponent: ShortcutDialog {
            screen: root.screen
            services: root.services
            skin: root.skin
            onDone: target => {
                const at = root.shortcutPrompt;
                root.shortcutPrompt = null;
                if (target !== "")
                    root.files.createNew("shortcut", target, at.col, at.row, root.spot());
            }
        }
    }

    Loader {
        active: root.committed && root.trustPrompt !== null
        sourceComponent: TrustQuestion {
            screen: root.screen
            services: root.services
            skin: root.skin
            shortcut: root.trustPrompt ?? root.noShortcut
            onDone: root.trustPrompt = null
        }
    }

    Loader {
        active: root.committed && root.emptyPrompt !== null
        sourceComponent: EmptyQuestion {
            screen: root.screen
            services: root.services
            skin: root.skin
            count: root.emptyPrompt?.count ?? 0
            where: root.emptyPrompt?.where ?? ""
            onDone: yes => {
                const token = root.emptyPrompt.token;
                root.emptyAsked = yes;
                root.emptyPrompt = null;
                if (yes)
                    root.files.emptyTrash(token);
            }
        }
    }
}
