// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph launcher: visual design adapted from glyph-rice launcher/Launcher.qml (GPL-3.0),
// rewritten for muda tokens, services, bus, responsive multi-column layout, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool warmed: false
    property int modeIndex: 0
    property int selectedIndex: 0
    property string queryText: ""
    property real gridContentY: 0
    property real gridViewportHeight: 0
    readonly property var rowSnapshotBox: ({ rows: [] })

    signal resetContentRequested()
    signal positionGridRequested(modelIdx: int, mode: int)

    ListModel {
        id: rowsModel
    }

    PanelLife {
        bus: root.bus
        slot: "launcher"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.open
        services: root.services
        keep: true
        delay: 350
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property var modeNames: root.finder ? ["apps", "style", "tray", "calc", "files"] : ["apps", "style", "tray", "calc"]
    readonly property var colours: pal
    readonly property var finder: root.services?.search?.available ? root.services.search : null
    readonly property bool finding: root.finder !== null && root.visible && root.trimmedQuery !== "" && (root.modeIndex === 0 || root.modeIndex === 4)
    readonly property string trimmedQuery: root.queryText.trim().toLowerCase()

    // Responsive card sizing: respects profile tokens while clamping cleanly on portrait/small monitors.
    readonly property int targetWidth: Math.max(360, Number(root.tokens?.width ?? 820))
    readonly property int targetHeight: Math.max(280, Number(root.tokens?.height ?? 560))
    readonly property int cornerRadius: Math.max(12, Number(root.tokens?.radius ?? 36))
    readonly property int topOffset: Math.max(16, Number(root.tokens?.offset ?? 96))

    readonly property int hostWidth: root.width > 0 ? root.width : (root.screen?.width ?? 1920)
    readonly property int hostHeight: root.height > 0 ? root.height : (root.screen?.height ?? 1080)
    readonly property int panelWidth: Math.max(300, Math.min(root.targetWidth, Math.max(300, root.hostWidth - 32)))
    readonly property int maxPanelHeight: Math.max(240, Math.min(root.targetHeight, Math.max(240, root.hostHeight - root.topOffset - 24)))
    readonly property bool compact: root.panelWidth < 620 || root.maxPanelHeight < 420

    readonly property int padX: root.compact ? 18 : 30
    readonly property int padY: root.compact ? 16 : 26
    readonly property int searchBarH: root.compact ? 46 : 60
    readonly property int discSize: root.compact ? 54 : 78
    readonly property int gridRowH: root.discSize + (root.compact ? 34 : 46)
    readonly property int headBaseH: root.compact ? 28 : 38

    readonly property bool canShowAlphaRail: root.modeIndex === 0
        && root.trimmedQuery === ""
        && !root.compact
        && root.maxPanelHeight >= 460

    readonly property int gridAvailWidth: Math.max(
        180,
        root.panelWidth - root.padX * 2 - (root.canShowAlphaRail ? 22 : 0)
    )
    readonly property int columnCount: Math.max(
        3,
        Math.min(6, Math.floor(root.gridAvailWidth / (root.compact ? 88 : 114)))
    )

    readonly property var normalizedApps: {
        if (!root.committed || (!root.warmed && !root.open))
            return [];
        const raw = root.services?.apps?.entries;
        const list = [];
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length; i++) {
                const e = raw[i];
                if (!e)
                    continue;
                const appId = String(e.id ?? "");
                const name = String(e.name ?? appId).trim();
                if (name === "" && appId === "")
                    continue;
                const iconPath = String(
                    e.iconPath
                    || ((root.services?.apps && typeof root.services.apps.iconFor === "function")
                        ? (root.services.apps.iconFor(appId) ?? "")
                        : "")
                );
                const disp = name !== "" ? name : appId;
                list.push({
                    kind: "app",
                    appId: appId,
                    name: disp,
                    nameLower: disp.toLowerCase(),
                    extra: appId.toLowerCase(),
                    iconSrc: iconPath,
                    keepOpen: false
                });
            }
        }
        list.sort((a, b) => {
            if (a.nameLower < b.nameLower)
                return -1;
            if (a.nameLower > b.nameLower)
                return 1;
            return a.name.localeCompare(b.name);
        });
        return list;
    }

    readonly property var favouriteIdSet: {
        const favs = root.services?.apps?.favourites;
        const map = ({});
        if (favs && typeof favs.length === "number") {
            for (let i = 0; i < favs.length; i++)
                map[String(favs[i])] = true;
        }
        return map;
    }

    readonly property var styleEntries: {
        const curMode = String(root.services?.profile?.mode ?? (pal.light ? "light" : "dark"));
        const profName = String(root.services?.profile?.name ?? "nothing");
        return [
            {
                kind: "styleMode",
                targetMode: "dark",
                name: root.tr("Dark"),
                nameLower: "dark night black",
                extra: "theme mode appearance",
                fillColor: "#0e0e0e",
                dotColor: "#d71921",
                activeNow: curMode !== "light",
                keepOpen: true
            },
            {
                kind: "styleMode",
                targetMode: "light",
                name: root.tr("Light"),
                nameLower: "light day white",
                extra: "theme mode appearance",
                fillColor: "#f1f1f1",
                dotColor: "#d71921",
                activeNow: curMode === "light",
                keepOpen: true
            },
            {
                kind: "styleInfo",
                name: profName.charAt(0).toUpperCase() + profName.slice(1),
                nameLower: profName.toLowerCase(),
                extra: "profile active skin",
                fillColor: pal.s2,
                dotColor: pal.fg,
                activeNow: true,
                keepOpen: true
            }
        ];
    }

    readonly property var trayEntries: {
        if (!root.visible || root.modeIndex !== 2)
            return [];
        const raw = root.services?.tray?.items;
        const out = [];
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length; i++) {
                const t = raw[i];
                if (!t)
                    continue;
                const tid = String(t.id ?? i);
                const tname = String(t.tooltipTitle ?? t.title ?? tid).trim();
                const rawIcon = String(t.icon ?? "");
                const resolvedTrayIcon = (rawIcon !== "" && root.services?.apps && typeof root.services.apps.iconForAny === "function")
                    ? String(root.services.apps.iconForAny([rawIcon]) ?? rawIcon)
                    : rawIcon;
                out.push({
                    kind: "tray",
                    trayId: tid,
                    trayRef: t,
                    name: tname !== "" ? tname : tid,
                    nameLower: (tname !== "" ? tname : tid).toLowerCase(),
                    extra: tid.toLowerCase(),
                    iconSrc: resolvedTrayIcon,
                    keepOpen: false
                });
            }
        }
        return out;
    }

    readonly property var layoutData: {
        if (!root.committed || (!root.warmed && !root.open)) {
            return {
                rows: [],
                flat: [],
                allItems: [],
                allStartModelIdx: -1,
                allTopY: 0,
                rowToModel: ({}),
                totalH: 0
            };
        }
        const q = root.trimmedQuery;
        const cols = root.columnCount;
        let blocks = [];

        if (root.modeIndex === 1) {
            const filteredStyles = root.filterItems(root.styleEntries, q);
            if (filteredStyles.length > 0)
                blocks = [{ head: root.tr("appearance"), sub: "", isAll: false, items: filteredStyles }];
        } else if (root.modeIndex === 2) {
            const filteredTray = root.filterItems(root.trayEntries, q);
            blocks = [{ head: root.tr("tray"), sub: String(filteredTray.length), isAll: false, items: filteredTray }];
        } else if (root.modeIndex === 0) {
            if (q !== "") {
                const hits = root.filterItems(root.normalizedApps, q);
                const files = (root.finder?.names ?? []).slice(0, cols).map(f => root.fileEntry(f));
                if (hits.length > 0 || files.length === 0)
                    blocks.push({ head: root.tr("results"), sub: String(hits.length), isAll: false, items: hits });
                if (files.length > 0)
                    blocks.push({ head: root.tr("files"), sub: "", isAll: false, items: files });
            } else {
                const pinned = [];
                for (let i = 0; i < root.normalizedApps.length && pinned.length < cols; i++) {
                    const a = root.normalizedApps[i];
                    if (root.favouriteIdSet[a.appId])
                        pinned.push(a);
                }
                if (pinned.length > 0 && pinned.length < root.normalizedApps.length)
                    blocks.push({ head: root.tr("pinned"), sub: "", isAll: false, items: pinned });
                blocks.push({
                    head: root.tr("all apps"),
                    sub: String(root.normalizedApps.length),
                    isAll: true,
                    items: root.normalizedApps
                });
            }
        }

        const rows = [];
        const flat = [];
        const allItems = [];
        const rowToModel = ({});
        let gridRowIdx = 0;
        let flatKey = 0;
        let allStartModelIdx = -1;
        let allTopY = 0;
        let totalH = 0;

        for (let bi = 0; bi < blocks.length; bi++) {
            const blk = blocks[bi];
            const topPad = bi > 0 ? (root.compact ? 12 : 20) : 2;
            const headRowH = topPad + root.headBaseH;
            rows.push({
                rowKind: "head",
                head: blk.head,
                sub: blk.sub,
                isAll: blk.isAll,
                topPad: topPad,
                rowHeight: headRowH,
                items: []
            });
            totalH += headRowH;

            if (blk.isAll) {
                allStartModelIdx = rows.length;
                allTopY = totalH;
            }

            const items = blk.items;
            for (let i = 0; i < items.length; i += cols) {
                const slice = [];
                for (let j = 0; j < cols && (i + j) < items.length; j++) {
                    const base = items[i + j];
                    const cellEntry = Object.assign({}, base, {
                        gridRow: gridRowIdx,
                        gridCol: j,
                        flatIndex: flatKey++
                    });
                    slice.push(cellEntry);
                    flat.push(cellEntry);
                    if (blk.isAll)
                        allItems.push(cellEntry);
                }
                rowToModel[gridRowIdx] = rows.length;
                rows.push({
                    rowKind: "cells",
                    head: "",
                    sub: "",
                    isAll: blk.isAll,
                    topPad: 0,
                    rowHeight: root.gridRowH,
                    items: slice
                });
                totalH += root.gridRowH;
                gridRowIdx++;
            }
        }

        return {
            rows: rows,
            flat: flat,
            allItems: allItems,
            allStartModelIdx: allStartModelIdx,
            allTopY: allTopY,
            rowToModel: rowToModel,
            totalH: totalH
        };
    }

    readonly property string visibleAlphaRange: {
        const items = root.layoutData.allItems;
        const cols = root.columnCount;
        if (!items || items.length === 0 || root.layoutData.allStartModelIdx < 0 || root.gridViewportHeight <= 0)
            return "";
        const top = root.layoutData.allTopY;
        const rh = root.gridRowH;
        const maxRow = Math.floor((items.length - 1) / cols);
        const r0 = Math.max(0, Math.min(maxRow, Math.floor((root.gridContentY - top) / rh)));
        const r1 = Math.max(r0, Math.min(maxRow, Math.floor((root.gridContentY + root.gridViewportHeight - top - 1) / rh)));
        const first = items[r0 * cols];
        const last = items[Math.min(items.length - 1, (r1 + 1) * cols - 1)];
        const a = first && first.name ? first.name.charAt(0).toUpperCase() : "";
        const b = last && last.name ? last.name.charAt(0).toUpperCase() : "";
        if (a === "")
            return "";
        return (a === b || b === "") ? a : `${a}–${b}`;
    }

    readonly property var calcState: root.modeIndex === 3
        ? root.evaluateArithmetic(root.queryText)
        : ({ valid: false, text: "" })

    readonly property int desiredBodyHeight: root.modeIndex === 4 ? 460 : root.modeIndex === 3
        ? (root.compact ? 116 : 168)
        : Math.max(root.compact ? 150 : 220, root.layoutData.totalH)

    readonly property int panelHeight: Math.max(
        Math.min(220, root.maxPanelHeight),
        Math.min(root.maxPanelHeight, root.padY * 2 + root.searchBarH + 16 + root.desiredBodyHeight)
    )

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function fileEntry(file: var): var {
        return {
            kind: "file",
            file: file,
            name: String(file.name),
            iconSrc: String(root.services?.apps?.iconForAny(root.finder?.icons(file) ?? []) ?? ""),
            keepOpen: false
        };
    }

    onFindingChanged: {
        if (root.finding)
            root.services.search.begin();
        else
            root.services?.search?.end();
    }
    onTrimmedQueryChanged: root.services?.search?.ask(root.queryText)

    function closePanel(): void {
        root.bus.close("launcher", root.screenNameKey);
    }

    function matchSubsequence(lowerName: string, q: string): var {
        if (q === "")
            return { score: 1, hl: [] };
        const hl = [];
        const at = lowerName.indexOf(q);
        if (at >= 0) {
            for (let k = 0; k < q.length; k++)
                hl.push(at + k);
            return { score: (at === 0 ? 100 : 60) - Math.min(40, at), hl: hl };
        }
        let pos = 0;
        for (let c = 0; c < q.length; c++) {
            pos = lowerName.indexOf(q.charAt(c), pos);
            if (pos < 0)
                return null;
            hl.push(pos++);
        }
        return { score: 15, hl: hl };
    }

    function filterItems(sourceList: var, q: string): var {
        const out = [];
        if (!sourceList || typeof sourceList.length !== "number")
            return out;
        for (let i = 0; i < sourceList.length; i++) {
            const it = sourceList[i];
            const m = root.matchSubsequence(String(it.nameLower ?? ""), q);
            if (m) {
                out.push(Object.assign({}, it, { hl: m.hl, score: m.score }));
            } else if (q !== "" && it.extra && String(it.extra).includes(q)) {
                out.push(Object.assign({}, it, { hl: [], score: 2 }));
            }
        }
        out.sort((a, b) => (b.score - a.score) || a.name.localeCompare(b.name));
        return out;
    }

    function escapeHtmlChar(ch: string): string {
        if (ch === "&")
            return "&amp;";
        if (ch === "<")
            return "&lt;";
        if (ch === ">")
            return "&gt;";
        if (ch === "\"")
            return "&quot;";
        return ch;
    }

    function formatHighlightedLabel(name: string, hlIndices: var, hiHex: string): string {
        if (!hlIndices || !hlIndices.length)
            return name;
        let out = "";
        for (let i = 0; i < name.length; i++) {
            const esc = root.escapeHtmlChar(name.charAt(i));
            if (hlIndices.includes(i))
                out += `<font color="${hiHex}">${esc}</font>`;
            else
                out += esc;
        }
        return out;
    }

    // Pure-JS recursive descent arithmetic parser (no eval, no external process).
    // Grammar:
    //   expr   := term (('+' | '-') term)*
    //   term   := power (('*' | '×' | '/' | '÷' | '%') power)*
    //   power  := unary ('^' power)?
    //   unary  := ('+' | '-') unary | primary
    //   primary:= NUMBER | '(' expr ')'
    function evaluateArithmetic(raw: string): var {
        const src = String(raw ?? "").trim();
        if (src === "")
            return { valid: false, text: "" };

        const tokens = [];
        let idx = 0;
        while (idx < src.length) {
            const ch = src.charAt(idx);
            if (ch === " " || ch === "\t" || ch === "_") {
                idx++;
                continue;
            }
            if ("+-*/%^()×÷".includes(ch)) {
                tokens.push({ type: "op", value: ch === "×" ? "*" : (ch === "÷" ? "/" : ch) });
                idx++;
                continue;
            }
            if ((ch >= "0" && ch <= "9") || ch === ".") {
                let start = idx;
                let dotCount = 0;
                while (idx < src.length) {
                    const c = src.charAt(idx);
                    if (c === ".") {
                        dotCount++;
                        if (dotCount > 1)
                            return { valid: false, text: "" };
                        idx++;
                    } else if (c >= "0" && c <= "9") {
                        idx++;
                    } else {
                        break;
                    }
                }
                const numStr = src.slice(start, idx);
                if (numStr === ".")
                    return { valid: false, text: "" };
                const val = Number(numStr);
                if (!Number.isFinite(val))
                    return { valid: false, text: "" };
                tokens.push({ type: "num", value: val });
                continue;
            }
            return { valid: false, text: "" };
        }

        if (tokens.length === 0)
            return { valid: false, text: "" };

        let pos = 0;
        let divZero = false;

        function peek() {
            return pos < tokens.length ? tokens[pos] : null;
        }

        function parseExpr() {
            let left = parseTerm();
            if (left === null)
                return null;
            while (true) {
                const t = peek();
                if (!t || t.type !== "op" || (t.value !== "+" && t.value !== "-"))
                    break;
                pos++;
                const right = parseTerm();
                if (right === null)
                    return null;
                left = t.value === "+" ? (left + right) : (left - right);
            }
            return left;
        }

        function parseTerm() {
            let left = parsePower();
            if (left === null)
                return null;
            while (true) {
                const t = peek();
                if (!t || t.type !== "op" || (t.value !== "*" && t.value !== "/" && t.value !== "%"))
                    break;
                pos++;
                const right = parsePower();
                if (right === null)
                    return null;
                if (t.value === "*") {
                    left = left * right;
                } else if (t.value === "/") {
                    if (right === 0) {
                        divZero = true;
                        return null;
                    }
                    left = left / right;
                } else {
                    if (right === 0) {
                        divZero = true;
                        return null;
                    }
                    left = left % right;
                }
            }
            return left;
        }

        function parsePower() {
            const base = parseUnary();
            if (base === null)
                return null;
            const t = peek();
            if (t && t.type === "op" && t.value === "^") {
                pos++;
                const exp = parsePower();
                if (exp === null)
                    return null;
                return Math.pow(base, exp);
            }
            return base;
        }

        function parseUnary() {
            const t = peek();
            if (!t)
                return null;
            if (t.type === "op" && (t.value === "+" || t.value === "-")) {
                pos++;
                const inner = parseUnary();
                if (inner === null)
                    return null;
                return t.value === "-" ? -inner : inner;
            }
            return parsePrimary();
        }

        function parsePrimary() {
            const t = peek();
            if (!t)
                return null;
            if (t.type === "num") {
                pos++;
                return t.value;
            }
            if (t.type === "op" && t.value === "(") {
                pos++;
                const val = parseExpr();
                if (val === null)
                    return null;
                const closing = peek();
                if (!closing || closing.type !== "op" || closing.value !== ")")
                    return null;
                pos++;
                return val;
            }
            return null;
        }

        const result = parseExpr();
        if (divZero)
            return { valid: false, text: root.tr("div / 0") };
        if (result === null || pos !== tokens.length || !Number.isFinite(result))
            return { valid: false, text: "" };

        const rounded = Math.abs(result) < 1e12 && Math.abs(result) >= 1e-9
            ? Number(result.toPrecision(12))
            : (result === 0 ? 0 : result);
        return { valid: true, text: String(rounded) };
    }

    function moveSelection(dRow: int, dCol: int): void {
        if (root.modeIndex === 4) {
            hitsLoader.item?.move(dRow);
            return;
        }
        const flat = root.layoutData.flat;
        if (!flat || flat.length === 0)
            return;
        const safeIdx = Math.max(0, Math.min(flat.length - 1, root.selectedIndex));
        if (dCol !== 0) {
            root.selectedIndex = (safeIdx + dCol + flat.length) % flat.length;
            root.ensureSelectedVisible();
            return;
        }
        const cur = flat[safeIdx];
        if (!cur)
            return;
        const targetGridRow = cur.gridRow + dRow;
        const modelIdx = root.layoutData.rowToModel[targetGridRow];
        if (modelIdx === undefined)
            return;
        const rowObj = root.layoutData.rows[modelIdx];
        if (!rowObj || !rowObj.items || rowObj.items.length === 0)
            return;
        let best = rowObj.items[0];
        for (let i = 1; i < rowObj.items.length; i++) {
            const candidate = rowObj.items[i];
            if (Math.abs(candidate.gridCol - cur.gridCol) < Math.abs(best.gridCol - cur.gridCol))
                best = candidate;
        }
        root.selectedIndex = best.flatIndex;
        root.ensureSelectedVisible();
    }

    function ensureSelectedVisible(): void {
        const flat = root.layoutData.flat;
        if (!flat || flat.length === 0)
            return;
        const cur = flat[Math.max(0, Math.min(flat.length - 1, root.selectedIndex))];
        if (!cur)
            return;
        const modelIdx = root.layoutData.rowToModel[cur.gridRow];
        if (modelIdx !== undefined)
            root.positionGridRequested(modelIdx, ListView.Contain);
    }

    function jumpToLetter(letter: string): void {
        const items = root.layoutData.allItems;
        if (!items || items.length === 0)
            return;
        for (let i = 0; i < items.length; i++) {
            const firstChar = items[i].name ? items[i].name.charAt(0).toUpperCase() : "";
            if (firstChar >= letter) {
                root.selectedIndex = items[i].flatIndex;
                const modelIdx = root.layoutData.rowToModel[items[i].gridRow];
                if (modelIdx !== undefined)
                    root.positionGridRequested(modelIdx, ListView.Beginning);
                return;
            }
        }
    }

    function rowSignature(r: var): string {
        if (!r)
            return "";
        if (r.rowKind === "head")
            return `H|${r.head}|${r.sub}|${r.isAll ? 1 : 0}|${r.topPad}|${r.rowHeight}`;
        const parts = [];
        const list = r.items ?? [];
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            const key = String(it.appId ?? it.trayId ?? it.name ?? "");
            const hl = it.hl && it.hl.length ? it.hl.join(",") : "";
            parts.push(`${it.kind}:${key}:${it.iconSrc ?? ""}:${it.fillColor ?? ""}:${it.activeNow ? 1 : 0}:${it.flatIndex}:${hl}`);
        }
        return `C|${r.rowHeight}|${parts.join(";")}`;
    }

    function toModelRow(r: var, slotIdx: int, sig: string): var {
        return {
            rowSlot: slotIdx,
            sig: sig,
            rowKind: String(r.rowKind ?? "cells"),
            head: String(r.head ?? ""),
            sub: String(r.sub ?? ""),
            isAll: Boolean(r.isAll),
            topPad: Number(r.topPad ?? 0),
            rowHeight: Number(r.rowHeight ?? root.gridRowH)
        };
    }

    function syncRowsModel(): void {
        const rows = root.layoutData.rows ?? [];
        root.rowSnapshotBox.rows = rows;
        const nextLen = rows.length;
        const curLen = rowsModel.count;
        const common = Math.min(curLen, nextLen);
        for (let i = 0; i < common; i++) {
            const r = rows[i];
            const sig = root.rowSignature(r);
            const prev = rowsModel.get(i);
            if (prev.sig !== sig || prev.rowSlot !== i)
                rowsModel.set(i, root.toModelRow(r, i, sig));
        }
        if (curLen > nextLen) {
            rowsModel.remove(nextLen, curLen - nextLen);
        } else {
            for (let i = curLen; i < nextLen; i++) {
                const r = rows[i];
                rowsModel.append(root.toModelRow(r, i, root.rowSignature(r)));
            }
        }
    }

    function triggerEntry(entry: var): void {
        if (!entry)
            return;
        if (entry.kind === "app") {
            root.closePanel();
            if (root.services?.apps && typeof root.services.apps.launch === "function")
                root.services.apps.launch(entry.appId);
        } else if (entry.kind === "file") {
            root.closePanel();
            root.finder?.open(entry.file);
        } else if (entry.kind === "styleMode") {
            if (root.services?.profile && typeof root.services.profile.setMode === "function")
                root.services.profile.setMode(entry.targetMode);
        } else if (entry.kind === "tray") {
            root.closePanel();
            const liveTrayItem = entry.trayRef?.item ?? entry.trayRef;
            if (liveTrayItem && typeof liveTrayItem.activate === "function" && !liveTrayItem.onlyMenu)
                liveTrayItem.activate();
        }
    }

    function activateCurrent(): void {
        if (!root.visible)
            return;
        if (root.modeIndex === 3) {
            root.closePanel();
            return;
        }
        if (root.modeIndex === 4) {
            hitsLoader.item?.start(hitsLoader.item.current, false);
            return;
        }
        const flat = root.layoutData.flat;
        if (!flat || flat.length === 0)
            return;
        const cur = flat[Math.max(0, Math.min(flat.length - 1, root.selectedIndex))];
        root.triggerEntry(cur);
    }

    visible: root.committed && (root.open || motion.running)
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-launcher-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Component.onCompleted: {
        if (root.bus && typeof root.bus.isOpen === "function")
            root.open = Boolean(root.bus.isOpen("launcher", root.screenNameKey));
        if (root.warmed || root.open)
            root.syncRowsModel();
    }

    onOpenChanged: {
        root.move();
        if (root.open) {
            root.warmed = true;
            root.queryText = "";
            root.modeIndex = 0;
            root.selectedIndex = 0;
            root.resetContentRequested();
        }
    }

    onVisibleChanged: {
        if (root.visible)
            root.resetContentRequested();
    }

    onModeIndexChanged: {
        root.selectedIndex = 0;
        root.positionGridRequested(0, ListView.Beginning);
    }

    onLayoutDataChanged: {
        root.syncRowsModel();
        const len = root.layoutData.flat ? root.layoutData.flat.length : 0;
        if (len === 0)
            root.selectedIndex = 0;
        else if (root.selectedIndex >= len)
            root.selectedIndex = len - 1;
    }

    GlyphPalette {
        id: pal

        tokens: root.tokens
    }

    GlyphFonts {
        id: fonts
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "launcher" && (screenName === "" || screenName === root.screenNameKey))
                root.open = isOpen;
        }
    }

    // Short and straight, see styles/nothing/Motion
    PanelMotion {
        id: motion
    }

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    Loader {
        id: contentLoader

        opacity: motion.fade

        anchors.fill: parent
        active: root.committed && (root.warmed || root.open)
        asynchronous: !root.open
        visible: root.visible
        enabled: root.open

        sourceComponent: FocusScope {
            id: contentScope

            anchors.fill: parent
            focus: root.visible

            function resetView(): void {
                searchInput.text = "";
                root.queryText = "";
                root.modeIndex = 0;
                root.selectedIndex = 0;
                gridList.contentY = 0;
                if (root.visible)
                    searchInput.forceActiveFocus();
            }

            Component.onCompleted: {
                root.gridContentY = gridList.contentY;
                root.gridViewportHeight = gridList.height;
                if (root.open)
                    contentScope.resetView();
            }

            Connections {
                target: root

                function onResetContentRequested(): void {
                    contentScope.resetView();
                }

                function onPositionGridRequested(modelIdx: int, mode: int): void {
                    if (rowsModel.count > 0 && modelIdx >= 0 && modelIdx < rowsModel.count)
                        gridList.positionViewAtIndex(modelIdx, mode);
                    else
                        gridList.contentY = 0;
                }
            }

            // Backdrop scrim; click outside panel closes launcher.
        Rectangle {
            anchors.fill: parent
            color: pal.fade(pal.bg, pal.light ? 0.72 : 0.76)

            MouseArea {
                anchors.fill: parent
                onClicked: root.closePanel()
            }
        }

        // Centered Glyph launcher card
        Rectangle {
            id: panelCard

            x: Math.max(16, Math.round((root.hostWidth - width) / 2))
            y: Math.min(root.topOffset, Math.max(16, root.hostHeight - height - 16))
            width: root.panelWidth
            height: root.panelHeight
            radius: root.cornerRadius
            color: pal.s1
            transform: Translate {
                y: (1 - motion.progress) * 12
            }
            border {
                width: 1
                color: pal.s3
            }

            MouseArea {
                anchors.fill: parent
                onClicked: searchInput.forceActiveFocus()
            }

            // Top search pill with magnifying lens, red caret TextInput, and mode chips
            Rectangle {
                id: searchPill

                x: root.padX
                y: root.padY
                width: parent.width - root.padX * 2
                height: root.searchBarH
                radius: height / 2
                color: pal.s2
                border {
                    width: 1
                    color: pal.s3
                }

                // Pure-QML magnifying glass glyph
                Item {
                    id: searchLens

                    x: root.compact ? 14 : 20
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16

                    Rectangle {
                        x: 1
                        y: 1
                        width: 11
                        height: 11
                        radius: 5.5
                        color: "transparent"
                        border {
                            width: 1.6
                            color: pal.grey
                        }
                    }

                    Rectangle {
                        x: 10
                        y: 11
                        width: 5.5
                        height: 1.6
                        radius: 0.8
                        rotation: 45
                        transformOrigin: Item.Left
                        color: pal.grey
                    }
                }

                TextInput {
                    id: searchInput

                    anchors {
                        left: searchLens.right
                        leftMargin: root.compact ? 10 : 14
                        right: modeChipsRow.left
                        rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    focus: root.visible
                    clip: true
                    color: pal.fg
                    selectionColor: pal.s3
                    selectedTextColor: pal.fg
                    font {
                        family: fonts.ui
                        pixelSize: root.compact ? 14 : 18
                    }
                    onTextChanged: {
                        root.queryText = searchInput.text;
                        root.selectedIndex = 0;
                    }

                    // Steady Nothing Red caret (no idle blink timer)
                    cursorDelegate: Rectangle {
                        width: 2
                        color: pal.accent
                        visible: searchInput.activeFocus
                    }

                    Text {
                        visible: searchInput.text.length === 0
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: [
                            root.tr("Search apps"),
                            root.tr("Switch dark or light style"),
                            root.tr("Apps in the background tray"),
                            root.tr("2 + 2, (18 * 4) / 3…"),
                            root.tr("Names and words inside files")
                        ][root.modeIndex] ?? ""
                        font: searchInput.font
                        color: pal.grey
                    }

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            root.closePanel();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.activateCurrent();
                        } else if (event.key === Qt.Key_Tab) {
                            root.modeIndex = (root.modeIndex + 1) % root.modeNames.length;
                        } else if (event.key === Qt.Key_Backtab) {
                            root.modeIndex = (root.modeIndex + root.modeNames.length - 1) % root.modeNames.length;
                        } else if (event.key === Qt.Key_Down) {
                            root.moveSelection(1, 0);
                        } else if (event.key === Qt.Key_Up) {
                            root.moveSelection(-1, 0);
                        } else if (
                            event.key === Qt.Key_Right
                            && (searchInput.text.length === 0 || searchInput.cursorPosition === searchInput.text.length)
                            && root.layoutData.flat.length > 0
                        ) {
                            root.moveSelection(0, 1);
                        } else if (
                            event.key === Qt.Key_Left
                            && (searchInput.text.length === 0 || searchInput.cursorPosition === 0)
                            && root.layoutData.flat.length > 0
                        ) {
                            root.moveSelection(0, -1);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }
                }

                // Mode selector chips (Tab / Shift+Tab or click)
                Row {
                    id: modeChipsRow

                    anchors {
                        right: parent.right
                        rightMargin: root.compact ? 6 : 10
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: root.compact ? 3 : 5

                    Repeater {
                        model: root.modeNames

                        Rectangle {
                            id: chipBox

                            required property string modelData
                            required property int index

                            readonly property bool activeMode: root.modeIndex === chipBox.index

                            width: chipText.implicitWidth + (root.compact ? 16 : 24)
                            height: root.compact ? 28 : 34
                            radius: height / 2
                            color: chipBox.activeMode ? pal.fg : "transparent"

                            GlyphLabel {
                                id: chipText

                                anchors.centerIn: parent
                                text: root.tr(chipBox.modelData)
                                px: root.compact ? 9 : 11
                                color: chipBox.activeMode ? pal.ink : pal.grey
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.modeIndex = chipBox.index;
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Mode 3: Pure-JS arithmetic calculator view
            Column {
                id: calcPanel

                visible: root.modeIndex === 3
                anchors {
                    left: parent.left
                    right: parent.right
                    top: searchPill.bottom
                    topMargin: root.compact ? 14 : 24
                    leftMargin: root.padX
                    rightMargin: root.padX
                }
                spacing: 8

                GlyphLabel {
                    text: root.calcState.valid
                        ? root.tr("result · ↵ close")
                        : root.tr("calculator")
                    px: root.compact ? 10 : 11
                    color: root.calcState.valid ? pal.accent : pal.grey
                }

                GlyphNum {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.calcState.text !== "" ? root.calcState.text : "—"
                    px: root.compact ? 46 : 84
                    color: root.calcState.valid ? pal.fg : pal.grey
                }
            }

            // Empty state when search or tray returns 0 items
            Column {
                visible: root.modeIndex < 3 && root.layoutData.flat.length === 0
                anchors.centerIn: gridList
                spacing: 8

                GlyphNum {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "0"
                    px: root.compact ? 36 : 52
                    color: pal.grey
                }

                GlyphLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.modeIndex === 2
                        ? root.tr("no background tray items")
                        : root.tr("no matches")
                    px: 11
                    color: pal.grey
                }
            }

            Loader {
                id: hitsLoader

                active: root.modeIndex === 4 && root.finder !== null
                x: root.padX
                y: gridList.y
                width: panelCard.width - root.padX * 2
                height: gridList.height
                sourceComponent: FileHits {
                    services: root.services
                    pal: root.colours
                    finder: root.finder
                    family: fonts.ui
                    onOpened: root.closePanel()
                }
            }

            // Virtualized multi-column ListView for APPS, STYLE, and TRAY
            ListView {
                id: gridList

                visible: root.modeIndex < 3
                x: root.padX
                y: searchPill.y + searchPill.height + (root.compact ? 10 : 16)
                width: root.gridAvailWidth
                height: Math.max(0, panelCard.height - y - root.padY)
                clip: true
                reuseItems: true
                cacheBuffer: 260
                boundsBehavior: Flickable.StopAtBounds
                model: rowsModel
                onContentYChanged: root.gridContentY = gridList.contentY
                onHeightChanged: root.gridViewportHeight = gridList.height

                delegate: Item {
                    id: rowDelegate

                    required property int rowSlot
                    required property string sig
                    required property string rowKind
                    required property string head
                    required property string sub
                    required property bool isAll
                    required property int topPad
                    required property int rowHeight

                    readonly property var rowItems: {
                        const _s = rowDelegate.sig;
                        void _s;
                        const rows = root.rowSnapshotBox.rows;
                        const r = (rows && rowDelegate.rowSlot >= 0 && rowDelegate.rowSlot < rows.length)
                            ? rows[rowDelegate.rowSlot]
                            : null;
                        return (r && r.items) ? r.items : [];
                    }

                    width: gridList.width
                    height: rowDelegate.rowHeight

                    // Section header row ("ALL APPS · 6" with live Doto letter range "B–T")
                    Row {
                        visible: rowDelegate.rowKind === "head"
                        y: rowDelegate.topPad
                        spacing: 12

                        GlyphNum {
                            visible: rowDelegate.isAll && root.visibleAlphaRange !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.visibleAlphaRange
                            px: root.compact ? 22 : 30
                            color: pal.fg
                        }

                        GlyphLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowDelegate.head
                                + (rowDelegate.sub !== "" ? ` · ${rowDelegate.sub}` : "")
                            px: root.compact ? 10 : 11
                            color: pal.grey
                        }
                    }

                    // Cell row (6 reusable permanent slots so typing never rebuilds delegates)
                    Row {
                        visible: rowDelegate.rowKind === "cells"
                        width: parent.width
                        height: parent.height

                        Repeater {
                            model: 6

                            Item {
                                id: cellItem

                                required property int index

                                readonly property var cellData: (rowDelegate.rowKind === "cells" && cellItem.index < rowDelegate.rowItems.length)
                                    ? rowDelegate.rowItems[cellItem.index]
                                    : null
                                readonly property bool hasCell: cellItem.cellData !== null
                                readonly property bool selected: cellItem.hasCell && root.selectedIndex === Number(cellItem.cellData.flatIndex)
                                readonly property bool isStyleSwatch: cellItem.hasCell && cellItem.cellData.fillColor !== undefined
                                readonly property string iconUrl: cellItem.hasCell ? String(cellItem.cellData.iconSrc ?? "") : ""
                                readonly property string itemName: cellItem.hasCell ? String(cellItem.cellData.name ?? "") : ""
                                readonly property var hlList: (cellItem.hasCell && cellItem.cellData.hl) ? cellItem.cellData.hl : []

                                visible: cellItem.hasCell
                                width: Math.floor(gridList.width / root.columnCount)
                                height: root.gridRowH

                                onIconUrlChanged: cellIcon.broken = false

                                Column {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    spacing: root.compact ? 6 : 9

                                    // Circular Glyph disc
                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: root.discSize + 10
                                        height: root.discSize + 10

                                        // Selection outer halo for color-sample style swatches
                                        Rectangle {
                                            visible: cellItem.selected && cellItem.isStyleSwatch
                                            anchors.centerIn: parent
                                            width: root.discSize + 10
                                            height: root.discSize + 10
                                            radius: (root.discSize + 10) / 2
                                            color: "transparent"
                                            border {
                                                width: 2
                                                color: pal.fg
                                            }
                                        }

                                        Rectangle {
                                            id: discCircle

                                            anchors.centerIn: parent
                                            width: root.discSize
                                            height: root.discSize
                                            radius: root.discSize / 2
                                            color: cellItem.isStyleSwatch
                                                ? cellItem.cellData.fillColor
                                                : (cellItem.selected ? pal.fg : pal.s2)
                                            border {
                                                width: 1
                                                color: cellItem.selected && !cellItem.isStyleSwatch ? pal.fg : pal.s3
                                            }

                                            Behavior on color {
                                                enabled: root.visible

                                                ColorAnimation {
                                                    duration: pal.glideMs
                                                }
                                            }

                                            // Style swatch inner accent circle + active indicator dot
                                            Rectangle {
                                                visible: cellItem.isStyleSwatch && cellItem.cellData.dotColor !== undefined
                                                anchors.centerIn: parent
                                                width: Math.round(root.discSize * 0.45)
                                                height: Math.round(root.discSize * 0.45)
                                                radius: width / 2
                                                color: (cellItem.hasCell && cellItem.cellData.dotColor !== undefined) ? cellItem.cellData.dotColor : "transparent"
                                            }

                                            Rectangle {
                                                visible: cellItem.isStyleSwatch && Boolean(cellItem.cellData.activeNow)
                                                anchors.centerIn: parent
                                                width: Math.max(8, Math.round(root.discSize * 0.16))
                                                height: width
                                                radius: width / 2
                                                color: "#ffffff"
                                            }

                                            // App / tray icon cached asynchronously at drawn size
                                            Image {
                                                id: cellIcon

                                                property bool broken: false

                                                anchors.centerIn: parent
                                                visible: cellItem.hasCell && !cellItem.isStyleSwatch
                                                width: Math.round(root.discSize * 0.50)
                                                height: Math.round(root.discSize * 0.50)
                                                source: (!cellItem.hasCell || cellItem.isStyleSwatch)
                                                    ? ""
                                                    : (cellIcon.broken
                                                        ? String(root.services?.apps?.genericIcon ?? "")
                                                        : cellItem.iconUrl)
                                                sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                                mipmap: true
                                                cache: true
                                                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                                                onStatusChanged: {
                                                    if (cellIcon.status === Image.Error && !cellIcon.broken)
                                                        cellIcon.broken = true;
                                                }
                                            }

                                            // Subtle red active-selection dot at 12 o'clock on selected app/tray disc
                                            Rectangle {
                                                visible: cellItem.selected && !cellItem.isStyleSwatch
                                                anchors {
                                                    horizontalCenter: parent.horizontalCenter
                                                    top: parent.top
                                                    topMargin: 5
                                                }
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: pal.accent
                                            }
                                        }
                                    }

                                    // App / item label with safe subsequence highlight
                                    Text {
                                        width: parent.width - 8
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        textFormat: cellItem.hlList.length > 0 ? Text.StyledText : Text.PlainText
                                        text: cellItem.hlList.length > 0
                                            ? root.formatHighlightedLabel(
                                                cellItem.itemName,
                                                cellItem.hlList,
                                                String(pal.fg)
                                            )
                                            : cellItem.itemName
                                        font {
                                            family: fonts.ui
                                            pixelSize: root.compact ? 12 : 14
                                        }
                                        color: cellItem.selected ? pal.fg : pal.grey
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: cellItem.hasCell
                                    hoverEnabled: cellItem.hasCell
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        if (cellItem.hasCell)
                                            root.selectedIndex = Number(cellItem.cellData.flatIndex);
                                    }
                                    onClicked: {
                                        if (cellItem.hasCell) {
                                            root.selectedIndex = Number(cellItem.cellData.flatIndex);
                                            root.triggerEntry(cellItem.cellData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right A–Z quick-jump alphabet rail
            Column {
                id: alphaRail

                visible: root.canShowAlphaRail
                    && root.layoutData.allItems.length > 0
                    && gridList.height >= 310
                anchors {
                    right: parent.right
                    rightMargin: 10
                    verticalCenter: gridList.verticalCenter
                }
                spacing: 2

                Repeater {
                    model: [
                        "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
                        "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z"
                    ]

                    Item {
                        id: letterSlot

                        required property string modelData

                        readonly property bool inVisibleWindow: {
                            const r = root.visibleAlphaRange;
                            if (r === "")
                                return false;
                            if (r.length === 1)
                                return letterSlot.modelData === r;
                            const first = r.charAt(0);
                            const last = r.charAt(r.length - 1);
                            return letterSlot.modelData >= first && letterSlot.modelData <= last;
                        }

                        width: 14
                        height: 11

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: letterSlot.modelData
                            font {
                                family: fonts.mono
                                pixelSize: 10
                            }
                            color: letterSlot.inVisibleWindow ? pal.fg : pal.grey
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.jumpToLetter(letterSlot.modelData);
                                searchInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }
        }
    }
}
