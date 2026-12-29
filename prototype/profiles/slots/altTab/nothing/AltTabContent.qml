// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Alt+Tab overlay body: MRU ordering, address-backed selection,
// stationary pointer guard, responsive multi-row grid, and dot-matrix chrome.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/nothing"

Item {
    id: contentRoot

    required property var services
    required property GlyphTheme theme
    property string screenName: ""
    property bool panelVisible: true
    property int initialStep: 1
    property bool initialAltHeld: false

    property string selectedAddress: ""
    property int fallbackIndex: 0
    property int pendingStepDir: 1
    property bool userMovedSelection: false
    property bool altHeld: false
    property bool pointerMovedSinceOpen: false
    property real initialPointerX: -1
    property real initialPointerY: -1
    property real openProgress: 0

    signal activateWindowRequested(addr: string, minimized: bool)
    signal closeRequested()
    signal closed()

    readonly property int selectedIndex: {
        const list = contentRoot.orderedWindows;
        if (list.length === 0)
            return 0;
        const found = contentRoot.indexOfAddress(contentRoot.selectedAddress);
        if (found >= 0)
            return found;
        return Math.max(0, Math.min(list.length - 1, contentRoot.fallbackIndex));
    }

    readonly property bool portrait: contentRoot.width < contentRoot.height
    readonly property int outerMarginX: Math.max(20, Math.round(contentRoot.width * 0.04))
    readonly property int outerMarginY: Math.max(24, Math.round(contentRoot.height * 0.06))
    readonly property int panePaddingX: contentRoot.portrait ? 20 : 28
    readonly property int panePaddingY: 20
    readonly property int tileSpacing: contentRoot.portrait ? 14 : 18
    readonly property int previewHeight: Math.round(
        Math.max(108, Math.min(contentRoot.height * 0.22, contentRoot.width * (contentRoot.portrait ? 0.24 : 0.18)))
    )
    readonly property int headerHeight: 40
    readonly property int minPreviewWidth: contentRoot.portrait ? 156 : 180
    readonly property int maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.82)

    readonly property int maxInnerWidth: Math.max(
        240,
        Math.min(
            Math.round(contentRoot.width * (contentRoot.portrait ? 0.90 : 0.78)),
            contentRoot.width - contentRoot.outerMarginX * 2 - contentRoot.panePaddingX * 2
        )
    )
    readonly property int maxInnerHeight: Math.max(
        180,
        contentRoot.height - contentRoot.outerMarginY * 2 - 140
    )

    readonly property int activeWorkspaceId: {
        const wm = contentRoot.services?.wm;
        if (!wm)
            return 1;
        if (wm.activeWorkspaceFor && contentRoot.screenName !== "") {
            const perMon = Number(wm.activeWorkspaceFor(contentRoot.screenName));
            if (perMon > 0)
                return perMon;
        }
        return Math.max(1, Number(wm.activeWorkspaceId) || 1);
    }

    readonly property var orderedWindows: {
        if (!contentRoot.panelVisible)
            return [];
        const raw = contentRoot.services?.wm?.toplevels ?? [];
        const scr = contentRoot.screenName;
        const activeWs = contentRoot.activeWorkspaceId;
        const tagged = [];

        for (let i = 0; i < raw.length; i++) {
            const item = raw[i];
            if (!item)
                continue;
            const isAct = Boolean(item.activated);
            const isMin = Boolean(item.isMinimized);
            const mon = String(item.monitor ?? "");
            const onScreen = scr === "" || mon === "" || mon === scr;
            const onWs = Number(item.workspaceId) === activeWs;

            const rawFhid = item.focusHistoryId;
            const fhid = (rawFhid !== undefined && rawFhid !== null && Number.isFinite(Number(rawFhid)) && Number(rawFhid) >= 0)
                ? Number(rawFhid)
                : -1;

            let rank = 3;
            if (isAct)
                rank = 0;
            else if (!isMin && onScreen && onWs)
                rank = 1;
            else if (!isMin)
                rank = 2;

            tagged.push({
                win: item,
                isAct: isAct,
                fhid: fhid,
                rank: rank,
                idx: i
            });
        }

        tagged.sort((a, b) => {
            if (a.isAct !== b.isAct)
                return a.isAct ? -1 : 1;
            if (a.fhid >= 0 && b.fhid >= 0 && a.fhid !== b.fhid)
                return a.fhid - b.fhid;
            if ((a.fhid >= 0) !== (b.fhid >= 0))
                return a.fhid >= 0 ? -1 : 1;
            if (a.rank !== b.rank)
                return a.rank - b.rank;
            return a.idx - b.idx;
        });
        return tagged.map(entry => entry.win);
    }

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    function cardSizeFor(win: var): size {
        const rawW = Number(win?.width) > 0 ? Number(win.width) : 240;
        const rawH = Number(win?.height) > 0 ? Number(win.height) : 150;
        const aspect = rawW / Math.max(1, rawH);
        const targetPreviewW = Math.round(contentRoot.previewHeight * aspect);
        const clampedPreviewW = Math.max(
            contentRoot.minPreviewWidth,
            Math.min(contentRoot.maxPreviewWidth, Math.min(contentRoot.maxInnerWidth, targetPreviewW))
        );
        return Qt.size(clampedPreviewW, contentRoot.headerHeight + contentRoot.previewHeight);
    }

    readonly property var arrangedRows: {
        const list = contentRoot.orderedWindows;
        const count = list.length;
        if (count === 0)
            return [];

        const items = [];
        for (let i = 0; i < count; i++) {
            const sz = contentRoot.cardSizeFor(list[i]);
            items.push({
                address: String(list[i]?.address ?? `idx-${i}`),
                win: list[i],
                flatIndex: i,
                cardWidth: sz.width,
                cardHeight: sz.height
            });
        }

        const maxRowW = contentRoot.maxInnerWidth;
        const rows = [];
        let currentRow = [];
        let currentW = 0;

        for (let i = 0; i < items.length; i++) {
            const entry = items[i];
            const gap = currentRow.length > 0 ? contentRoot.tileSpacing : 0;
            if (currentRow.length > 0 && (currentW + gap + entry.cardWidth > maxRowW)) {
                rows.push(currentRow);
                currentRow = [entry];
                currentW = entry.cardWidth;
            } else {
                currentRow.push(entry);
                currentW += gap + entry.cardWidth;
            }
        }
        if (currentRow.length > 0)
            rows.push(currentRow);
        return rows;
    }

    readonly property int widestRowWidth: {
        const rows = contentRoot.arrangedRows;
        let maxW = 0;
        for (let r = 0; r < rows.length; r++) {
            const row = rows[r];
            let w = 0;
            for (let c = 0; c < row.length; c++)
                w += row[c].cardWidth + (c > 0 ? contentRoot.tileSpacing : 0);
            if (w > maxW)
                maxW = w;
        }
        return maxW;
    }

    readonly property int totalRowsHeight: {
        const rows = contentRoot.arrangedRows;
        if (rows.length === 0)
            return 0;
        const cardH = contentRoot.headerHeight + contentRoot.previewHeight;
        return rows.length * cardH + (rows.length - 1) * contentRoot.tileSpacing;
    }

    function indexOfAddress(addr: string): int {
        if (addr === "")
            return -1;
        const list = contentRoot.orderedWindows;
        for (let i = 0; i < list.length; i++) {
            if (String(list[i]?.address ?? "") === addr)
                return i;
        }
        return -1;
    }

    function selectAtIndex(idx: int, markUserMoved: bool): void {
        const list = contentRoot.orderedWindows;
        if (list.length === 0) {
            contentRoot.selectedAddress = "";
            contentRoot.fallbackIndex = 0;
            return;
        }
        const clamped = Math.max(0, Math.min(list.length - 1, idx));
        if (markUserMoved)
            contentRoot.userMovedSelection = true;
        contentRoot.fallbackIndex = clamped;
        contentRoot.selectedAddress = String(list[clamped]?.address ?? "");
    }

    function resetPointerGuard(): void {
        contentRoot.pointerMovedSinceOpen = false;
        contentRoot.initialPointerX = -1;
        contentRoot.initialPointerY = -1;
    }

    onOrderedWindowsChanged: {
        const list = contentRoot.orderedWindows;
        const count = list.length;
        if (count === 0) {
            contentRoot.selectedAddress = "";
            contentRoot.fallbackIndex = 0;
        } else if (!contentRoot.userMovedSelection) {
            contentRoot.applyInitialSelection();
        } else {
            const found = contentRoot.indexOfAddress(contentRoot.selectedAddress);
            if (found >= 0) {
                contentRoot.fallbackIndex = found;
            } else {
                const clamped = Math.max(0, Math.min(count - 1, contentRoot.fallbackIndex));
                contentRoot.fallbackIndex = clamped;
                contentRoot.selectedAddress = String(list[clamped]?.address ?? "");
            }
        }
    }

    function applyInitialSelection(): void {
        const count = contentRoot.orderedWindows.length;
        if (count <= 1) {
            contentRoot.selectAtIndex(0, false);
            return;
        }
        if (contentRoot.pendingStepDir < 0)
            contentRoot.selectAtIndex(count - 1, false);
        else
            contentRoot.selectAtIndex(1, false);
    }

    function resetInitialSelection(stepDir: int): void {
        contentRoot.pendingStepDir = stepDir;
        contentRoot.userMovedSelection = false;
        contentRoot.applyInitialSelection();
    }

    function stepSelection(delta: int, holdAltModifier: bool): void {
        if (holdAltModifier)
            contentRoot.altHeld = true;
        const count = contentRoot.orderedWindows.length;
        if (count <= 0)
            return;
        const nextIdx = ((contentRoot.selectedIndex + delta) % count + count) % count;
        contentRoot.selectAtIndex(nextIdx, true);
        ensureSelectedRowVisible();
    }

    function moveVertical(rowDelta: int): void {
        const rows = contentRoot.arrangedRows;
        if (rows.length <= 1)
            return;
        const curIdx = contentRoot.selectedIndex;
        let curRow = 0;
        let curCol = 0;
        for (let r = 0; r < rows.length; r++) {
            for (let c = 0; c < rows[r].length; c++) {
                if (rows[r][c].flatIndex === curIdx) {
                    curRow = r;
                    curCol = c;
                    break;
                }
            }
        }
        const nextRow = ((curRow + rowDelta) % rows.length + rows.length) % rows.length;
        const nextCol = Math.min(curCol, rows[nextRow].length - 1);
        contentRoot.selectAtIndex(rows[nextRow][nextCol].flatIndex, true);
        ensureSelectedRowVisible();
    }

    function ensureSelectedRowVisible(): void {
        const rows = contentRoot.arrangedRows;
        for (let r = 0; r < rows.length; r++) {
            for (let c = 0; c < rows[r].length; c++) {
                if (rows[r][c].flatIndex === contentRoot.selectedIndex) {
                    const step = contentRoot.headerHeight + contentRoot.previewHeight + contentRoot.tileSpacing;
                    const top = r * step - rowsView.topMargin;
                    const bottom = (r + 1) * step - contentRoot.tileSpacing + rowsView.bottomMargin - rowsView.height;
                    rowsView.contentY = Math.min(top, Math.max(bottom, rowsView.contentY));
                    return;
                }
            }
        }
    }

    function activateWindowByAddress(addr: string, idxFallback: int): void {
        const list = contentRoot.orderedWindows;
        let win = null;
        if (addr !== "") {
            const found = contentRoot.indexOfAddress(addr);
            if (found >= 0)
                win = list[found];
        }
        if (!win && idxFallback >= 0 && idxFallback < list.length)
            win = list[idxFallback];
        const targetAddr = win ? String(win?.address ?? "") : "";
        const wasMin = Boolean(win?.isMinimized);
        if (targetAddr !== "")
            contentRoot.activateWindowRequested(targetAddr, wasMin);
        else
            contentRoot.closeRequested();
    }

    function commitSelection(): void {
        contentRoot.altHeld = false;
        activateWindowByAddress(contentRoot.selectedAddress, contentRoot.selectedIndex);
    }

    function closeWindowByAddress(addr: string, idxFallback: int): void {
        const list = contentRoot.orderedWindows;
        let win = null;
        if (addr !== "") {
            const found = contentRoot.indexOfAddress(addr);
            if (found >= 0)
                win = list[found];
        }
        if (!win && idxFallback >= 0 && idxFallback < list.length)
            win = list[idxFallback];
        if (!win)
            return;
        const targetAddr = String(win?.address ?? "");
        if (targetAddr !== "")
            contentRoot.services.wm.closeWindow(targetAddr);
        if (list.length <= 1)
            contentRoot.closeRequested();
    }

    function open(stepDir: int, holdAltModifier: bool): void {
        closeAnim.stop();
        contentRoot.altHeld = holdAltModifier;
        contentRoot.resetPointerGuard();
        rowsView.contentY = 0;
        resetInitialSelection(stepDir);
        contentRoot.openProgress = 0;
        openAnim.start();
        contentRoot.forceActiveFocus();
    }

    function close(): void {
        contentRoot.altHeld = false;
        openAnim.stop();
        if (!closeAnim.running)
            closeAnim.start();
    }

    focus: true

    Component.onCompleted: {
        if (contentRoot.panelVisible)
            contentRoot.open(contentRoot.initialStep, contentRoot.initialAltHeld);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) {
            contentRoot.altHeld = true;
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape) {
            contentRoot.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            if (event.modifiers & Qt.AltModifier)
                contentRoot.altHeld = true;
            contentRoot.stepSelection((event.modifiers & Qt.ShiftModifier) ? -1 : 1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Backtab) {
            if (event.modifiers & Qt.AltModifier)
                contentRoot.altHeld = true;
            contentRoot.stepSelection(-1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
            contentRoot.stepSelection(1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
            contentRoot.stepSelection(-1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            contentRoot.moveVertical(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            contentRoot.moveVertical(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            if (contentRoot.orderedWindows.length > 0) {
                contentRoot.selectAtIndex(0, true);
                contentRoot.ensureSelectedRowVisible();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            if (contentRoot.orderedWindows.length > 0) {
                contentRoot.selectAtIndex(contentRoot.orderedWindows.length - 1, true);
                contentRoot.ensureSelectedRowVisible();
            }
            event.accepted = true;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && !event.isAutoRepeat) {
            contentRoot.commitSelection();
            event.accepted = true;
        } else if (event.key === Qt.Key_Delete && !event.isAutoRepeat) {
            contentRoot.closeWindowByAddress(contentRoot.selectedAddress, contentRoot.selectedIndex);
            event.accepted = true;
        }
    }

    Keys.onReleased: event => {
        if ((event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) && !event.isAutoRepeat && contentRoot.altHeld) {
            contentRoot.altHeld = false;
            contentRoot.commitSelection();
            event.accepted = true;
        }
    }

    NumberAnimation {
        id: openAnim

        target: contentRoot
        property: "openProgress"
        to: 1
        duration: 140
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: closeAnim

        NumberAnimation {
            target: contentRoot
            property: "openProgress"
            to: 0
            duration: 110
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: contentRoot.closed()
        }
    }

    HoverHandler {
        id: rootPointerTracker

        onPointChanged: {
            if (contentRoot.pointerMovedSinceOpen)
                return;
            const pos = rootPointerTracker.point.position;
            if (contentRoot.initialPointerX < 0 && contentRoot.initialPointerY < 0) {
                contentRoot.initialPointerX = pos.x;
                contentRoot.initialPointerY = pos.y;
            } else if (Math.abs(pos.x - contentRoot.initialPointerX) > 3
                    || Math.abs(pos.y - contentRoot.initialPointerY) > 3) {
                contentRoot.pointerMovedSinceOpen = true;
            }
        }
    }

    // Subtle monochrome scrim; clicking outside dismisses.
    Rectangle {
        anchors.fill: parent
        color: contentRoot.theme.fade(contentRoot.theme.bg, contentRoot.theme.light ? 0.62 : 0.72)
        opacity: contentRoot.openProgress

        MouseArea {
            anchors.fill: parent
            onClicked: contentRoot.closeRequested()
        }
    }

    // Centered Nothing floating switcher container
    Rectangle {
        id: switcherCard

        readonly property bool hasWindows: contentRoot.orderedWindows.length > 0
        readonly property int bodyWidth: hasWindows
            ? Math.max(320, contentRoot.widestRowWidth)
            : 300
        readonly property int bodyHeight: hasWindows
            ? Math.min(contentRoot.totalRowsHeight + 16, contentRoot.maxInnerHeight)
            : 124

        anchors.centerIn: parent
        width: Math.min(
            contentRoot.width - contentRoot.outerMarginX * 2,
            switcherCard.bodyWidth + contentRoot.panePaddingX * 2
        )
        height: Math.min(
            contentRoot.height - contentRoot.outerMarginY * 2,
            headerRow.implicitHeight + footerRow.implicitHeight + switcherCard.bodyHeight + contentRoot.panePaddingY * 2 + 28
        )
        radius: 28
        color: contentRoot.theme.s1
        border {
            width: 1
            color: contentRoot.theme.s3
        }
        opacity: contentRoot.openProgress
        scale: 0.96 + 0.04 * contentRoot.openProgress

        MouseArea {
            anchors.fill: parent
            onClicked: event => event.accepted = true
        }

        ColumnLayout {
            anchors {
                fill: parent
                leftMargin: contentRoot.panePaddingX
                rightMargin: contentRoot.panePaddingX
                topMargin: contentRoot.panePaddingY
                bottomMargin: contentRoot.panePaddingY
            }
            spacing: 14

            // Top bar: DotMark + WINDOWS + dot-matrix count
            RowLayout {
                id: headerRow

                Layout.fillWidth: true
                spacing: 10

                DotMark {
                    Layout.alignment: Qt.AlignVCenter
                    dotColor: contentRoot.theme.fg
                    centerColor: contentRoot.theme.accent
                }

                GlyphLabel {
                    Layout.alignment: Qt.AlignVCenter
                    text: contentRoot.tr("window switcher")
                    px: 11
                    color: contentRoot.theme.grey
                }

                Item {
                    Layout.fillWidth: true
                }

                GlyphLabel {
                    Layout.alignment: Qt.AlignVCenter
                    visible: switcherCard.hasWindows
                    text: `${contentRoot.selectedIndex + 1} / ${contentRoot.orderedWindows.length}`
                    px: 11
                    color: contentRoot.theme.grey
                }

                GlyphNum {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(contentRoot.orderedWindows.length).padStart(2, "0")
                    px: 22
                    color: contentRoot.theme.fg
                }
            }

            // Empty state
            Item {
                visible: !switcherCard.hasWindows
                Layout.fillWidth: true
                Layout.fillHeight: true

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    GlyphNum {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "00"
                        px: 42
                        color: contentRoot.theme.mute
                    }

                    GlyphLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: contentRoot.tr("no open windows")
                        px: 11
                        color: contentRoot.theme.grey
                    }
                }
            }

            // Window rows viewport
            Flickable {
                id: rowsView

                visible: switcherCard.hasWindows
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: rowsColumn.implicitHeight
                topMargin: 8
                bottomMargin: 8
                interactive: contentHeight + topMargin + bottomMargin > height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: rowsColumn

                    width: rowsView.width
                    spacing: contentRoot.tileSpacing

                    Repeater {
                        model: contentRoot.arrangedRows.length

                        delegate: Row {
                            id: rowItem

                            required property int index

                            readonly property var rowEntries: contentRoot.arrangedRows[rowItem.index] ?? []

                            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                            spacing: contentRoot.tileSpacing

                            Repeater {
                                model: ScriptModel {
                                    objectProp: "address"
                                    values: rowItem.rowEntries
                                }

                                delegate: AltTabCard {
                                    id: tileCard

                                    required property var modelData

                                    services: contentRoot.services
                                    theme: contentRoot.theme
                                    toplevel: tileCard.modelData.win
                                    panelVisible: contentRoot.panelVisible
                                    pointerEnabled: contentRoot.pointerMovedSinceOpen
                                    selected: (contentRoot.selectedAddress !== "" && tileCard.address !== "")
                                        ? (contentRoot.selectedAddress === tileCard.address)
                                        : (contentRoot.selectedIndex === Number(tileCard.modelData.flatIndex))
                                    cardWidth: Number(tileCard.modelData.cardWidth) || 220
                                    cardHeight: Number(tileCard.modelData.cardHeight) || 176
                                    headerHeight: contentRoot.headerHeight

                                    onHoveredChanged: {
                                        if (tileCard.hovered && contentRoot.pointerMovedSinceOpen)
                                            contentRoot.selectAtIndex(Number(tileCard.modelData.flatIndex), true);
                                    }
                                    onActivateRequested: contentRoot.activateWindowByAddress(tileCard.address, Number(tileCard.modelData.flatIndex))
                                    onCloseWindowRequested: contentRoot.closeWindowByAddress(tileCard.address, Number(tileCard.modelData.flatIndex))
                                }
                            }
                        }
                    }
                }
            }

            // Bottom monospace key legend
            RowLayout {
                id: footerRow

                Layout.fillWidth: true
                spacing: 14

                GlyphLabel {
                    text: `tab ${contentRoot.tr("cycle")}`
                    px: 10
                    color: contentRoot.theme.grey
                }

                GlyphLabel {
                    visible: !contentRoot.portrait
                    text: `↵ ${contentRoot.tr("switch")}`
                    px: 10
                    color: contentRoot.theme.grey
                }

                GlyphLabel {
                    visible: !contentRoot.portrait
                    text: `del ${contentRoot.tr("close")}`
                    px: 10
                    color: contentRoot.theme.grey
                }

                Item {
                    Layout.fillWidth: true
                }

                GlyphLabel {
                    text: `esc ${contentRoot.tr("cancel")}`
                    px: 10
                    color: contentRoot.theme.grey
                }
            }
        }
    }
}
