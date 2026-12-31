// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    property bool open: false

    property string mode: "apps"
    property int sel: 0
    property Item hotCell: null
    property var peek: null
    property bool menuOpen: false
    readonly property bool appMenuOpen: root.menuOpen && Boolean(root.peek?.entries)

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property real t: motion.progress
    readonly property var finder: root.services.search ?? null
    readonly property bool finds: Boolean(root.finder?.available)
    readonly property var modes: root.finds ? ["apps", "files", "style", "tray", "calc"] : ["apps", "style", "tray", "calc"]
    readonly property string query: search.text.trim()
    readonly property string words: root.fold(root.query)
    readonly property bool finding: root.finds && root.visible && root.query !== "" && ["apps", "files"].includes(root.mode)
    readonly property int cols: Math.max(3, Math.min(6, Math.floor((panel.width - 68) / 120)))
    readonly property var hints: ({
        apps: root.tr("Search apps"),
        files: root.tr("Names and words inside files"),
        style: root.tr("Dark, light and the accent colour"),
        tray: root.tr("Apps in the background tray"),
        calc: root.tr("2 + 2, 20 usd to eur…")
    })

    readonly property var apps: Array.from(root.services.apps?.entries ?? []).map(e => ({
        id: e.id,
        name: e.name || e.id,
        lower: root.fold(e.name || e.id),
        extra: root.fold(`${e.id} ${e.genericName}`),
        picture: e.iconPath,
        role: e.role,
        uses: Number(e.frequency) || 0,
        run: () => root.services.apps.launch(e.id)
    })).sort((a, b) => a.name.localeCompare(b.name))

    readonly property var first: {
        const pins = Array.from(root.services.apps?.favourites ?? []);
        const pinned = pins.map(id => root.apps.find(a => a.id === id)).filter(a => a);
        const used = root.apps.filter(a => a.uses > 0 && !pinned.includes(a)).sort((a, b) => b.uses - a.uses);
        return pinned.concat(used).slice(0, root.cols);
    }

    readonly property var tray: !root.visible || root.mode !== "tray" ? [] : Array.from(root.services.tray?.items ?? []).map(i => {
        const name = i.tooltipTitle || i.title || i.id;
        return {
            name: name,
            lower: root.fold(name),
            extra: root.fold(i.id),
            picture: root.services.apps.iconForTray(i),
            tray: i.item,
            keep: Boolean(i.item?.onlyMenu),
            run: () => {
                if (!i.item?.onlyMenu)
                    i.item?.activate();
            }
        };
    })

    readonly property var styles: {
        const accent = root.services.accent;
        const now = String(accent?.value ?? "").toLowerCase();
        const colours = ["#d71921", "#ff5a1f", "#f5c518", "#3ba55d", "#2f7de1", "#8c8c8c"];
        const modeOf = (name, light, fill, dot) => ({
            name: name, lower: root.fold(name), extra: "mode", keep: true, fill: fill, dot: dot, now: Theme.light === light,
            run: () => root.services.profile.setMode(light ? "light" : "dark")
        });
        const colourOf = hex => ({
            name: hex.toUpperCase(), lower: hex, extra: "accent colour", keep: true, fill: hex, now: !accent.automatic && now === hex,
            run: () => accent.pick(hex)
        });
        const all = [...new Set([...colours, ...Array.from(accent?.recent ?? [])])];
        return [
            { head: root.tr("appearance"), items: [modeOf(root.tr("Dark"), false, "#0e0e0e", "#f2f2f2"), modeOf(root.tr("Light"), true, "#f1f1f1", "#101010")] },
            { head: root.tr("accent"), items: !accent ? [] : [{
                name: root.tr("Wallpaper"), lower: root.fold(root.tr("Wallpaper")), extra: "accent colour", keep: true, fill: Theme.s2,
                dot: accent.fromWallpaper || Theme.grey, now: accent.automatic, run: () => accent.setAutomatic(true)
            }, ...all.map(colourOf)] }
        ];
    }

    readonly property string rates: {
        const day = root.finder?.answer || root.finder?.sum ? root.finder.ratesOf(root.query) : "";
        return day === "" ? "" : ` · ${root.tr("rates of %1").arg(day)}`;
    }

    readonly property var plan: {
        const q = root.words;
        let blocks = [];
        if (root.mode === "style") {
            blocks = root.styles.map(b => ({ head: b.head, items: root.filter(b.items, q) }));
        } else if (root.mode === "tray") {
            blocks = [{ head: root.tr("tray"), items: root.filter(root.tray, q), count: true }];
        } else if (root.mode === "apps" && q) {
            const files = Array.from(root.finds ? root.finder.names : []).slice(0, root.cols).map(f => ({
                name: f.name,
                picture: root.services.apps.iconForAny(root.finder.icons(f)),
                run: () => root.finder.open(f)
            }));
            const found = root.filter(root.apps, q);
            const programs = { head: root.tr("results"), items: found, count: true };
            const pages = {
                head: root.tr("settings"),
                items: Array.from(root.services.pages?.search(root.query) ?? []).slice(0, root.cols).map(p => ({
                    name: p.name,
                    role: "settings",
                    run: () => root.services.session.openSettings(p.page)
                }))
            };
            const answer = root.finder?.answer ?? "";
            const sum = {
                head: `↵ ${root.tr("copy")}${root.rates}`,
                items: answer === "" ? [] : [{ name: answer, sum: true, keep: true, run: () => {
                    root.finder.copyAnswer();
                    root.close();
                } }]
            };
            blocks = [sum, ...(found[0]?.score > 11 ? [programs, pages] : [pages, programs]), { head: root.tr("files"), items: files }];
        } else if (root.mode === "apps") {
            blocks = [{ head: root.tr("recent"), items: root.first }, { head: root.tr("all apps"), items: root.apps, count: true, all: true }];
        }

        const rows = [], flat = [], rowAt = [];
        let allTop = -1, height = 0;
        for (const block of blocks.filter(b => b.items.length > 0)) {
            const pad = rows.length ? 26 : block.all ? 16 : 6;
            rows.push({ head: block.head + (block.count ? ` · ${block.items.length}` : ""), all: Boolean(block.all), pad: pad });
            height += pad + 44;
            if (block.all)
                allTop = height;
            for (let i = 0; i < block.items.length; i += root.cols) {
                const row = rowAt.length;
                const cells = block.items.slice(i, i + root.cols).map((item, col) => Object.assign({}, item, { row: row, col: col, k: flat.length + col }));
                flat.push(...cells);
                rowAt.push(rows.length);
                rows.push({ cells: cells });
                height += 140;
            }
        }
        return { rows: rows, flat: flat, rowAt: rowAt, allTop: allTop, height: height };
    }

    function wholeRows(room: real): real {
        if (root.plan.height <= room)
            return root.plan.height;
        let top = 0, whole = 0;
        for (const row of root.plan.rows) {
            top += row.cells ? 140 : row.pad + 44;
            if (top > room)
                break;
            if (row.cells)
                whole = top;
        }
        return whole;
    }
    readonly property var flat: root.plan.flat
    readonly property var cur: root.flat[root.sel] ?? null
    readonly property var all: root.mode === "apps" && !root.words ? root.flat.slice(root.flat.length - root.apps.length) : []

    readonly property string range: {
        if (!root.all.length || root.plan.allTop < 0 || list.height <= 0)
            return "";
        const last = Math.floor((root.all.length - 1) / root.cols);
        const rowOf = y => Math.max(0, Math.min(last, Math.floor((y - root.plan.allTop) / 140)));
        const a = root.letter(root.all[rowOf(list.contentY) * root.cols]);
        const b = root.letter(root.all[Math.min(root.all.length - 1, (rowOf(list.contentY + list.height - 1) + 1) * root.cols - 1)]);
        return a === b || !b ? a : `${a}–${b}`;
    }

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function fold(text: string): string {
        return String(text ?? "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }

    function letter(app: var): string {
        return String(app?.lower ?? "").charAt(0).toUpperCase();
    }

    function match(name: string, q: string): var {
        const at = name.indexOf(q);
        if (at >= 0)
            return { score: (at === 0 ? 100 : 50) - at, hl: Array.from(q, (c, k) => at + k) };
        const hl = [];
        let i = 0;
        for (const c of q) {
            i = name.indexOf(c, i);
            if (i < 0)
                return null;
            hl.push(i++);
        }
        return { score: 10, hl: hl };
    }

    function filter(items: var, q: string): var {
        if (!q)
            return items;
        const out = [];
        for (const it of items) {
            const m = root.match(it.lower, q);
            if (m)
                out.push(Object.assign({}, it, m));
            else if (it.extra.includes(q))
                out.push(Object.assign({}, it, { score: 11, hl: [] }));
        }
        return out.sort((a, b) => b.score - a.score || (b.uses ?? 0) - (a.uses ?? 0));
    }

    function marked(name: string, hl: var): string {
        return Array.from(name, (c, i) => {
            const e = c === "<" ? "&lt;" : c === "&" ? "&amp;" : c;
            return hl.includes(i) ? `<font color="${Theme.fg}">${e}</font>` : e;
        }).join("");
    }

    function close(): void {
        root.bus.close("launcher", root.screenNameKey);
    }

    function step(by: int): void {
        root.mode = root.modes[(root.modes.indexOf(root.mode) + by + root.modes.length) % root.modes.length];
    }

    function move(dr: int, dc: int): void {
        if (root.mode === "files")
            return hits.item?.move(dr);
        if (!root.cur)
            return;
        if (dc) {
            root.sel = (root.sel + dc + root.flat.length) % root.flat.length;
            return;
        }
        const cells = root.plan.rows[root.plan.rowAt[root.cur.row + dr]]?.cells;
        if (cells)
            root.sel = cells[Math.min(root.cur.col, cells.length - 1)].k;
    }

    function launch(): void {
        if (!root.open)
            return;
        if (root.mode === "files")
            return hits.item?.start(hits.item.current, false);
        if (root.mode === "calc") {
            if (root.finder?.sum)
                Quickshell.clipboardText = root.finder.sum;
            return root.close();
        }
        const it = root.cur;
        if (!it)
            return;
        if (it.tray && it.keep)
            return cellMenu.peekAt(it);
        if (!it.keep)
            root.close();
        it.run();
    }

    function openAppMenu(item: var): void {
        const row = item?.id ? list.itemAtIndex(root.plan.rowAt[item.row]) : null;
        if (!row)
            return;
        const at = row.mapToItem(stage, (item.col + 0.5) * list.width / root.cols, 0);
        root.sel = item.k;
        root.peek = {
            x: at.x,
            top: at.y,
            y: at.y + 118,
            entries: root.services.apps.menu(item.id, ["favourite"]).map(e => ({ text: e.text, enabled: true, stays: !e.leaves, triggered: e.run }))
        };
        root.menuOpen = true;
    }

    function menuKey(key: int): bool {
        if (!root.appMenuOpen)
            return false;
        if (key === Qt.Key_Down || key === Qt.Key_Tab)
            cellMenu.step(1);
        else if (key === Qt.Key_Up || key === Qt.Key_Backtab)
            cellMenu.step(-1);
        else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && cellMenu.current >= 0)
            cellMenu.press(cellMenu.entries[cellMenu.current]);
        else
            root.menuOpen = false;
        return true;
    }

    function jump(letter: string): void {
        const app = root.all.find(a => root.letter(a) >= letter);
        if (!app)
            return;
        root.sel = app.k;
        list.positionViewAtIndex(root.plan.rowAt[app.row], ListView.Beginning);
    }

    function start(): void {
        search.text = "";
        root.menuOpen = false;
        root.mode = "apps";
        root.sel = 0;
        list.contentY = 0;
        search.input.forceActiveFocus();
    }

    function show(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    onOpenChanged: {
        if (root.open)
            root.start();
        root.menuOpen = false;
        root.show();
    }
    onCommittedChanged: root.show()
    Component.onCompleted: {
        if (root.open)
            root.start();
        root.show();
    }
    onVisibleChanged: {
        if (root.visible)
            search.input.forceActiveFocus();
    }
    onQueryChanged: {
        root.sel = 0;
        root.finder?.ask?.(root.query);
        root.finder?.wonder(root.mode === "apps" ? root.query : "");
        reckon.restart();
    }
    onFindingChanged: root.finding ? root.finder.begin() : root.finder?.end()
    onModeChanged: {
        root.sel = 0;
        list.contentY = 0;
        root.menuOpen = false;
        root.finder?.wonder(root.mode === "apps" ? root.query : "");
        reckon.restart();
    }
    onFlatChanged: root.sel = Math.max(0, Math.min(root.sel, root.flat.length - 1))
    onSelChanged: {
        if (root.cur)
            list.positionViewAtIndex(root.sel < root.cols ? 0 : root.plan.rowAt[root.cur.row], ListView.Contain);
    }

    visible: root.committed && (root.open || motion.running)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "muda-proto-launcher-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.open && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    PanelMotion {
        id: motion

        enterTime: Math.round(350 * Motion.factor)
        exitTime: Math.round(350 * Motion.factor)
    }

    Timer {
        id: reckon

        interval: 120
        onTriggered: root.finder?.reckon?.(root.mode === "calc" ? root.query : "")
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: motion.fade

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    FocusScope {
        id: stage

        readonly property real s: Math.max(1, Theme.scaleOf(root.screen))
        readonly property real edge: Math.min(140, stage.height * (stage.height < 800 ? 0.06 : 0.13))

        width: (root.screen?.width ?? parent.width) / stage.s
        height: (root.screen?.height ?? parent.height) / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        focus: true
        enabled: root.open

        Rectangle {
            id: panel

            x: (stage.width - width) / 2
            y: stage.edge + 24 * (1 - root.t)
            width: Math.min(860, stage.width - 32)
            height: Math.min(stage.height - 2 * stage.edge, 30 + 66 + 20 + 34 + (root.mode === "calc" ? 200 : root.mode === "files" ? 620 : Math.max(180, root.wholeRows(stage.height - 2 * stage.edge - 150))))
            opacity: motion.fade
            radius: Theme.corner(44)
            color: Theme.surf("panels")
            border { width: 1; color: Theme.rim("panels") }

            MouseArea {
                anchors.fill: parent
            }

            SearchPill {
                id: search

                x: 34
                y: 30
                width: parent.width - 68
                hint: root.hints[root.mode]
                chips: root.modes.map(m => root.tr(m))
                at: root.modes.indexOf(root.mode)
                onPicked: i => root.mode = root.modes[i]

                input.Keys.onPressed: event => {
                    const text = search.input;
                    const key = event.key;
                    if (root.menuKey(key))
                        return event.accepted = true;
                    if (key === Qt.Key_Menu)
                        root.openAppMenu(root.cur);
                    else if (key === Qt.Key_Escape && root.menuOpen)
                        root.menuOpen = false;
                    else if (key === Qt.Key_Escape)
                        root.close();
                    else if (key === Qt.Key_Return || key === Qt.Key_Enter)
                        root.launch();
                    else if (key === Qt.Key_Tab)
                        root.step(1);
                    else if (key === Qt.Key_Backtab)
                        root.step(-1);
                    else if (key === Qt.Key_Down)
                        root.move(1, 0);
                    else if (key === Qt.Key_Up)
                        root.move(-1, 0);
                    else if (key === Qt.Key_Right && text.cursorPosition === text.length && root.flat.length)
                        root.move(0, 1);
                    else if (key === Qt.Key_Left && text.cursorPosition === 0 && root.flat.length)
                        root.move(0, -1);
                    else
                        return;
                    event.accepted = true;
                }
            }

            Column {
                visible: root.mode === "calc"
                x: 34
                y: search.y + search.height + 30
                width: parent.width - 68
                spacing: 10

                Lb {
                    text: root.finder?.sum ? `↵ ${root.tr("copy")}${root.rates}` : root.tr("calculator")
                }

                Num {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.finder?.sum || "—"
                    font.pixelSize: 96
                }
            }

            Lb {
                visible: ["apps", "style", "tray"].includes(root.mode) && root.flat.length === 0
                anchors.centerIn: list
                text: root.mode === "tray" && !root.words ? root.tr("no background tray items") : root.tr("no matches")
            }

            Loader {
                id: hits

                active: root.mode === "files"
                anchors.fill: list
                sourceComponent: FileHits {
                    services: root.services
                    finder: root.finder
                    onOpened: root.close()
                }
            }

            ListView {
                id: list

                visible: ["apps", "style", "tray"].includes(root.mode)
                anchors { left: parent.left; right: parent.right; top: search.bottom; bottom: parent.bottom; topMargin: 20; leftMargin: 34; rightMargin: 34; bottomMargin: 34 }
                clip: true
                cacheBuffer: 280
                boundsBehavior: Flickable.StopAtBounds
                model: root.plan.rows

                delegate: Item {
                    id: line

                    required property var modelData
                    readonly property bool heads: line.modelData.head !== undefined

                    width: list.width
                    height: line.heads ? line.modelData.pad + 44 : 140

                    Row {
                        visible: line.heads
                        y: line.modelData.pad ?? 0
                        spacing: 14

                        Num {
                            visible: Boolean(line.modelData.all)
                            anchors.baseline: title.baseline
                            text: root.range
                            font.pixelSize: 34
                        }

                        Lb {
                            id: title

                            text: line.modelData.head ?? ""
                        }
                    }

                    Row {
                        Repeater {
                            model: line.modelData.cells ?? []

                            Cell {}
                        }
                    }
                }
            }

            Column {
                visible: root.all.length > 0 && panel.height > 130 + height
                anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 130 }

                Repeater {
                    model: [..."ABCDEFGHIJKLMNOPQRSTUVWXYZ"]

                    Text {
                        id: rail

                        required property string modelData

                        width: 20
                        height: 16
                        horizontalAlignment: Text.AlignHCenter
                        text: rail.modelData
                        font { family: Theme.mono; pixelSize: 10 }
                        color: railArea.containsMouse || root.range && rail.modelData >= root.range[0] && rail.modelData <= root.range[root.range.length - 1] ? Theme.fg : Theme.grey

                        MouseArea {
                            id: railArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.jump(rail.modelData)
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.appMenuOpen
            visible: enabled
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: root.menuOpen = false
        }

        TrayMenu {
            id: cellMenu

            shown: root.menuOpen && (root.mode === "tray" || root.appMenuOpen)
            peek: root.peek
            hot: root.hotCell !== null
            stageWidth: stage.width
            stageHeight: stage.height
            onAway: root.menuOpen = false
            onDone: root.close()

            function peekAt(item: var): void {
                const cell = [item.k % root.cols, Math.floor(item.k / root.cols)];
                const at = list.mapToItem(stage, (cell[0] + 0.5) * list.width / root.cols, 50 + cell[1] * 140 - list.contentY);
                root.peek = { tray: item.tray, x: at.x, top: at.y, y: at.y + 118 };
                root.menuOpen = true;
            }
        }
    }

    component Cell: Item {
        id: cell

        required property var modelData
        readonly property bool on: root.sel === cell.modelData.k
        readonly property var hl: cell.modelData.hl ?? []

        width: cell.modelData.sum ? list.width : list.width / root.cols
        height: 130

        Num {
            visible: Boolean(cell.modelData.sum)
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            elide: Text.ElideRight
            text: visible ? cell.modelData.name : ""
            font.pixelSize: 96
            color: cell.on ? Theme.fg : Theme.grey
        }

        Rectangle {
            id: disc

            visible: !cell.modelData.sum
            anchors.horizontalCenter: parent.horizontalCenter
            width: 88
            height: 88
            radius: 44
            color: cell.modelData.fill ?? (cell.on ? Theme.fg : area.pressed ? Theme.mute : area.containsMouse ? Theme.s3 : Theme.tile("panels"))
            border { width: cell.modelData.fill ? 1 : 0; color: Theme.s3 }

            Rectangle {
                visible: cell.on && Boolean(cell.modelData.fill)
                anchors.centerIn: parent
                width: 84
                height: 84
                radius: 42
                color: "transparent"
                border { width: 3; color: Theme.on(disc.color) }
            }

            Rectangle {
                id: inner

                visible: Boolean(cell.modelData.dot)
                anchors.centerIn: parent
                width: 40
                height: 40
                radius: 20
                color: cell.modelData.dot ?? "transparent"
            }

            Rectangle {
                visible: Boolean(cell.modelData.now)
                anchors.centerIn: parent
                width: 14
                height: 14
                radius: 7
                color: Theme.on(inner.visible ? inner.color : disc.color)
            }

            Loader {
                anchors.centerIn: parent
                active: !cell.modelData.fill && !cell.modelData.sum
                sourceComponent: AppSign {
                    active: root.visible
                    names: cell.modelData.id ? [cell.modelData.id] : []
                    role: cell.modelData.role ?? ""
                    picture: cell.modelData.picture ?? ""
                    lit: cell.on
                }
            }
        }

        Text {
            visible: !cell.modelData.sum
            anchors { horizontalCenter: parent.horizontalCenter; top: disc.bottom; topMargin: 10 }
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: cell.hl.length ? Text.StyledText : Text.PlainText
            text: cell.hl.length ? root.marked(cell.modelData.name, cell.hl) : cell.modelData.name
            font { family: Theme.ui; pixelSize: 14 }
            color: cell.on ? Theme.fg : Theme.grey
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: event => {
                if (event.button === Qt.RightButton && !cell.modelData.tray)
                    return root.openAppMenu(cell.modelData);
                root.sel = cell.modelData.k;
                root.launch();
            }
            onContainsMouseChanged: {
                if (!cell.modelData.tray)
                    return;
                if (!area.containsMouse) {
                    if (root.hotCell === cell)
                        root.hotCell = null;
                    return;
                }
                root.hotCell = cell;
                root.sel = cell.modelData.k;
                if (cell.modelData.tray.hasMenu)
                    cellMenu.peekAt(cell.modelData);
                else
                    root.menuOpen = false;
            }
        }
    }
}
