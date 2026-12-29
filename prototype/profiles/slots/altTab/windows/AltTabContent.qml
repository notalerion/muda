// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Item {
    id: contentRoot

    required property var services
    property string screenName: ""
    property bool panelVisible: true
    property real availableWidth: 1920
    property real availableHeight: 1080
    property int initialStep: 1
    property bool initialAltHeld: false
    property var mruStamps: ({})

    property string selectedAddress: ""
    property int fallbackIndex: 0
    property int pendingStepDir: 1
    property bool userMovedSelection: false
    property bool altHeld: false
    property bool pointerMovedSinceOpen: false
    property real initialPointerX: -1
    property real initialPointerY: -1
    property real openProgress: 0

    readonly property int selectedIndex: {
        const list = contentRoot.orderedWindows;
        if (list.length === 0)
            return 0;
        const found = contentRoot.indexOfAddress(contentRoot.selectedAddress);
        if (found >= 0)
            return found;
        return Math.max(0, Math.min(list.length - 1, contentRoot.fallbackIndex));
    }

    signal commitWindowRequested(string address, bool isMinimized)
    signal closeRequested()
    signal closed()

    readonly property real hostW: contentRoot.availableWidth > 0 ? contentRoot.availableWidth : Math.max(340, contentRoot.width)
    readonly property real hostH: contentRoot.availableHeight > 0 ? contentRoot.availableHeight : Math.max(240, contentRoot.height)
    readonly property int outerMarginX: Math.max(24, Math.round(contentRoot.hostW * 0.04))
    readonly property int outerMarginY: Math.max(28, Math.round(contentRoot.hostH * 0.06))
    readonly property int panePadding: 60
    readonly property int tileSpacing: 24
    readonly property int previewHeight: Math.round(Math.max(120, Math.min(contentRoot.hostH * 0.24, contentRoot.hostW * 0.2)))
    readonly property int headerHeight: 42
    readonly property int minPreviewWidth: 164
    readonly property int maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.86)

    readonly property int maxInnerWidth: Math.max(
        240,
        Math.min(Math.round(contentRoot.hostW * 0.735), contentRoot.hostW - contentRoot.outerMarginX * 2 - contentRoot.panePadding * 2)
    )
    readonly property int effectiveMaxRowWidth: contentRoot.maxInnerWidth
    readonly property int maxInnerHeight: Math.max(
        190,
        contentRoot.hostH - contentRoot.outerMarginY * 2 - contentRoot.panePadding * 2
    )
    readonly property int cardWindowWidth: Math.ceil(switcherPane.implicitWidth) + 32
    readonly property int cardWindowHeight: Math.ceil(switcherPane.implicitHeight) + 32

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
            // Settings > Multitasking: only the desktop in use, which every screen has its own of
            if (contentRoot.services?.multitasking?.get("altTabWindows") === "current" && Number(item.workspaceId) !== Number(contentRoot.services.wm.activeWorkspaceFor?.(mon) ?? activeWs))
                continue;

            const addr = String(item.address ?? "");
            const stamp = Number(contentRoot.mruStamps?.[addr] ?? 0) || 0;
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
                stamp: stamp,
                isAct: isAct,
                fhid: fhid,
                rank: rank,
                idx: i
            });
        }

        tagged.sort((a, b) => {
            if (a.stamp !== b.stamp)
                return b.stamp - a.stamp;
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

    function cardSizeFor(win: var): size {
        const rawW = Number(win?.width) > 0 ? Number(win.width) : 240;
        const rawH = Number(win?.height) > 0 ? Number(win.height) : 150;
        const aspect = rawW / Math.max(1, rawH);
        const targetPreviewW = Math.round(contentRoot.previewHeight * aspect);
        const clampedPreviewW = Math.max(
            contentRoot.minPreviewWidth,
            Math.min(contentRoot.maxPreviewWidth, Math.min(contentRoot.effectiveMaxRowWidth, targetPreviewW))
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

        const maxRowW = contentRoot.effectiveMaxRowWidth;

        const rows = [];
        let currentRow = [];
        let currentW = 0;

        for (let i = 0; i < items.length; i++) {
            const entry = items[i];
            const gap = currentRow.length > 0 ? contentRoot.tileSpacing : 0;

            const exceedsMax = currentRow.length > 0 && (currentW + gap + entry.cardWidth > maxRowW);
            if (exceedsMax) {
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
        if (win) {
            const targetAddr = String(win?.address ?? "");
            if (targetAddr !== "") {
                contentRoot.commitWindowRequested(targetAddr, Boolean(win?.isMinimized));
                return;
            }
        }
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
        } else if (event.key === Qt.Key_Right) {
            contentRoot.stepSelection(1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            contentRoot.stepSelection(-1, false);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            contentRoot.moveVertical(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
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

    PropertyAnimation {
        id: openAnim

        target: contentRoot
        property: "openProgress"
        to: 1
        duration: 250
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0, 0, 0, 1, 1, 1]
    }

    SequentialAnimation {
        id: closeAnim

        PropertyAnimation {
            target: contentRoot
            property: "openProgress"
            to: 0
            duration: 167
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [1, 0, 1, 1, 1, 1]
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

    MouseArea {
        anchors.fill: parent
        onClicked: contentRoot.closeRequested()
    }

    WPane {
        id: switcherPane

        anchors.centerIn: parent
        radius: Looks.radius.large
        color: Looks.colors.bgPanelFooterBackground
        borderColor: Looks.colors.bg2Border
        opacity: contentRoot.openProgress
        scale: 0.96 + 0.04 * contentRoot.openProgress

        contentItem: Item {
            id: paneBody

            readonly property bool hasWindows: contentRoot.orderedWindows.length > 0

            implicitWidth: paneBody.hasWindows
                ? contentRoot.widestRowWidth + contentRoot.panePadding * 2
                : 300
            implicitHeight: paneBody.hasWindows
                ? Math.min(contentRoot.totalRowsHeight, contentRoot.maxInnerHeight) + contentRoot.panePadding * 2
                : 108

            MouseArea {
                anchors.fill: parent
                onClicked: event => event.accepted = true
            }

            Column {
                anchors.centerIn: parent
                visible: !paneBody.hasWindows
                spacing: 8

                FluentIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    icon: "desktop"
                    implicitSize: 24
                    color: Looks.colors.subfg
                }

                WText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: contentRoot.services.i18n.tr("No open windows")
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.large
                }
            }

            // Not a ListView: the bar reserves its space after opening, the cards shrink, and a list keeps the old positions
            StyledFlickable {
                id: rowsView

                visible: paneBody.hasWindows
                anchors {
                    fill: parent
                    // Room for the ring around the selected card
                    margins: contentRoot.panePadding - 12
                }
                topMargin: 12
                bottomMargin: 12
                contentWidth: width
                contentHeight: rowsColumn.implicitHeight
                interactive: contentHeight + topMargin + bottomMargin > height
                clip: interactive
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
                                    toplevel: tileCard.modelData.win
                                    panelVisible: contentRoot.panelVisible
                                    pointerEnabled: contentRoot.pointerMovedSinceOpen
                                    selected: (contentRoot.selectedAddress !== "" && tileCard.address !== "")
                                        ? (contentRoot.selectedAddress === tileCard.address)
                                        : (contentRoot.selectedIndex === Number(tileCard.modelData.flatIndex))
                                    cardWidth: Number(tileCard.modelData.cardWidth) || 240
                                    cardHeight: Number(tileCard.modelData.cardHeight) || 186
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
        }
    }
}
