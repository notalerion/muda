// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/{clip/Clip,launcher/Launcher}.qml (numbers, chips, white choice): window overview, drag-to-workspace,
// and bottom dot-matrix workspace dock.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: contentRoot

    required property var services
    required property GlyphTheme theme
    property string screenName: ""
    property bool panelVisible: true
    property real screenWidth: 1920
    property real screenHeight: 1080

    property bool draggingWindow: false
    property alias openProgress: motion.progress
    property var hoveredWorkspace: null
    property int sel: -1

    signal closeRequested()
    signal closed()

    readonly property bool portrait: contentRoot.width < contentRoot.height
    readonly property real padding: Math.min(44, Math.max(16, Math.round(contentRoot.width * 0.035)))
    readonly property real spacing: contentRoot.portrait ? 14 : 20
    readonly property int topBarHeight: 48
    readonly property int dockHeight: contentRoot.portrait ? 142 : 162
    readonly property real maxWindowHeight: Math.min(
        280,
        Math.max(140, Math.round((contentRoot.height - contentRoot.topBarHeight - contentRoot.dockHeight - 72) * 0.46))
    )
    readonly property real maxWindowWidth: Math.min(
        660,
        Math.max(200, contentRoot.width - contentRoot.padding * 2)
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

    // Desktops of this screen: { id, number, name }. After them comes "New desktop"
    readonly property var desktops: {
        if (!contentRoot.panelVisible)
            return [];
        const wm = contentRoot.services?.wm;
        const of = name => wm?.desktopsFor?.(name) ?? (wm?.workspaces ?? [1]).map((id, i) => ({ id: id, number: i + 1, name: "" }));
        // With one list for all screens there is nothing to add
        if (!contentRoot.allScreens || wm?.desktopWay === "linked" || wm?.desktopWay === "shared")
            return of(contentRoot.screenName);
        const others = Quickshell.screens.map(s => s.name).filter(n => n !== contentRoot.screenName);
        return [].concat(...[contentRoot.screenName, ...others].map(n => [...of(n)]));
    }
    readonly property bool manyScreens: Quickshell.screens.length > 1
    readonly property bool allScreens: contentRoot.manyScreens && contentRoot.services?.multitasking?.get("taskViewScreens") === "all"

    function showScreens(which: string): void {
        contentRoot.services?.multitasking?.set("taskViewScreens", which);
    }

    // The other screen at a point of this one: a drag goes on beyond its edge
    function screenAt(x: real, y: real): string {
        const here = Quickshell.screens.find(s => s.name === contentRoot.screenName);
        if (!here || (x >= 0 && y >= 0 && x < here.width && y < here.height))
            return "";
        const gx = here.x + x;
        const gy = here.y + y;
        return Quickshell.screens.find(s => s !== here && gx >= s.x && gy >= s.y && gx < s.x + s.width && gy < s.y + s.height)?.name ?? "";
    }

    readonly property int workspaceSlotCount: contentRoot.panelVisible ? contentRoot.desktops.length + 1 : 0

    readonly property var visibleToplevels: {
        if (!contentRoot.panelVisible)
            return [];
        const list = contentRoot.services?.wm?.toplevels ?? [];
        const activeWs = contentRoot.activeWorkspaceId;
        const scr = contentRoot.screenName;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (!item)
                continue;
            const mon = String(item.monitor ?? "");
            const onThisScreen = scr === "" || mon === "" || mon === scr;
            const isMin = Boolean(item.isMinimized);
            const wsId = Number(item.workspaceId) || 0;
            const there = contentRoot.allScreens && !onThisScreen;
            if (there ? isMin || wsId === contentRoot.services.wm.activeWorkspaceFor(mon) : isMin || wsId === activeWs)
                out.push(item);
        }
        return out;
    }

    readonly property var arrangedToplevels: {
        const maxRowWidth = Math.max(200, contentRoot.width - contentRoot.padding * 2);
        const list = contentRoot.visibleToplevels;
        const count = list.length;
        const rows = [];

        let i = 0;
        while (i < count) {
            const row = [];
            let rowWidth = 0;
            let j = i;
            while (j < count) {
                const win = list[j];
                const scaled = contentRoot.scaleWindow(win, contentRoot.maxWindowWidth, contentRoot.maxWindowHeight);
                const gap = row.length > 0 ? contentRoot.spacing : 0;
                if (rowWidth + gap + scaled.width <= maxRowWidth || row.length === 0) {
                    row.push(win);
                    rowWidth += gap + scaled.width;
                    j += 1;
                } else {
                    break;
                }
            }
            rows.push(row);
            i = j;
        }
        return rows;
    }

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    function scaleWindow(win, maxW, maxH): size {
        const w = Number(win?.width) > 0 ? Number(win.width) : maxW;
        const h = Number(win?.height) > 0 ? Number(win.height) : maxH;
        const s = Math.min(maxW / w, maxH / h);
        return Qt.size(Math.max(150, Math.round(w * s)), Math.max(96, Math.round(h * s)));
    }

    function toplevelsForWorkspace(wsId: int): var {
        if (!contentRoot.panelVisible)
            return [];
        const list = contentRoot.services?.wm?.toplevels ?? [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item && !item.isMinimized && Number(item.workspaceId) === wsId)
                out.push(item);
        }
        return out;
    }

    function step(by: int): void {
        const n = contentRoot.visibleToplevels.length;
        if (n > 0)
            contentRoot.sel = contentRoot.sel < 0 ? (by > 0 ? 0 : n - 1) : (contentRoot.sel + by + n) % n;
        contentRoot.follow();
    }

    function stepRow(by: int): void {
        const rows = contentRoot.arrangedToplevels;
        const at = contentRoot.rowOfSel();
        if (contentRoot.sel < 0 || !rows[at.row + by])
            return contentRoot.sel < 0 ? contentRoot.step(by) : undefined;
        contentRoot.sel = rows.slice(0, at.row + by).reduce((n, r) => n + r.length, 0) + Math.min(at.col, rows[at.row + by].length - 1);
        contentRoot.follow();
    }

    function rowOfSel(): var {
        let left = contentRoot.sel;
        for (let row = 0; row < contentRoot.arrangedToplevels.length; row++) {
            if (left < contentRoot.arrangedToplevels[row].length)
                return { row: row, col: left };
            left -= contentRoot.arrangedToplevels[row].length;
        }
        return { row: 0, col: 0 };
    }

    function follow(): void {
        if (contentRoot.sel >= 0)
            windowListView.positionViewAtIndex(contentRoot.rowOfSel().row, ListView.Contain);
    }

    function enter(win: var): void {
        const address = String(win?.address ?? "");
        if (address !== "" && win.isMinimized)
            contentRoot.services.wm.restoreWindow(address);
        else if (address !== "")
            contentRoot.services.wm.focusWindow(address);
        contentRoot.closeRequested();
    }

    function open(): void {
        contentRoot.sel = -1;
        contentRoot.services?.wm?.refresh?.();
        contentRoot.hoveredWorkspace = null;
        contentRoot.draggingWindow = false;
        windowListView.contentY = 0;
        Motion.services = contentRoot.services;
        motion.open();
        contentRoot.forceActiveFocus();
    }

    function close(): void {
        motion.close();
    }

    function underFingers(to: var): void {
        if (to.settle)
            motion.settle();
        else
            motion.follow(to.at);
    }

    function closeImmediately(): void {
        motion.reset();
        contentRoot.closeRequested();
        contentRoot.closed();
    }

    focus: true

    Component.onCompleted: {
        if (contentRoot.panelVisible)
            contentRoot.open();
    }

    onVisibleToplevelsChanged: contentRoot.sel = Math.min(contentRoot.sel, contentRoot.visibleToplevels.length - 1)
    Keys.onPressed: event => {
        const key = event.key;
        const chosen = contentRoot.visibleToplevels[contentRoot.sel] ?? null;
        if (key === Qt.Key_Escape)
            contentRoot.closeRequested();
        else if (key === Qt.Key_Right || key === Qt.Key_Tab)
            contentRoot.step(1);
        else if (key === Qt.Key_Left || key === Qt.Key_Backtab)
            contentRoot.step(-1);
        else if (key === Qt.Key_Down || key === Qt.Key_Up)
            contentRoot.stepRow(key === Qt.Key_Down ? 1 : -1);
        else if (chosen && (key === Qt.Key_Return || key === Qt.Key_Enter))
            contentRoot.enter(chosen);
        else if (chosen && key === Qt.Key_Delete)
            contentRoot.services.wm.closeWindow(chosen.address);
        else
            return;
        event.accepted = true;
    }

    PanelMotion {
        id: motion

        onClosed: contentRoot.closed()
    }

    // Solid monochrome Nothing scrim (no heavy blur)
    Rectangle {
        anchors.fill: parent
        opacity: motion.fade
        color: contentRoot.theme.fade(contentRoot.theme.bg, contentRoot.theme.light ? 0.93 : 0.94)
    }

    MouseArea {
        z: 0
        anchors.fill: parent
        onClicked: contentRoot.closeRequested()
    }

    // Top monochrome header bar
    RowLayout {
        id: topHeader

        z: 3
        opacity: motion.fade
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 16
            leftMargin: contentRoot.padding
            rightMargin: contentRoot.padding
        }
        height: contentRoot.topBarHeight
        spacing: 12

        Num {
            Layout.alignment: Qt.AlignVCenter
            text: contentRoot.desktops.find(d => d.id === contentRoot.activeWorkspaceId)?.number ?? 1
            font.pixelSize: 44
        }

        Lb {
            Layout.alignment: Qt.AlignVCenter
            text: `${contentRoot.tr("desktop")} · ${contentRoot.visibleToplevels.length === 1 ? contentRoot.tr("1 window") : `${contentRoot.visibleToplevels.length} ${contentRoot.tr("windows")}`}`
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            Layout.alignment: Qt.AlignVCenter
            visible: contentRoot.manyScreens
            text: contentRoot.tr("all screens")
            on: contentRoot.allScreens
            onTapped: contentRoot.showScreens(contentRoot.allScreens ? "current" : "all")
        }

        Chip {
            Layout.alignment: Qt.AlignVCenter
            text: `esc ${contentRoot.tr("close")}`
            onTapped: contentRoot.closeRequested()
        }
    }

    // Empty desktop state
    Column {
        z: 1
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -(contentRoot.dockHeight - contentRoot.topBarHeight) / 2
        }
        visible: contentRoot.visibleToplevels.length === 0
        opacity: motion.fade
        spacing: 12

        Num {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "00"
            font.pixelSize: 96
            color: Theme.grey
        }

        Lb {
            anchors.horizontalCenter: parent.horizontalCenter
            text: contentRoot.tr("no open windows")
        }
    }

    // Window grid overview
    ListView {
        id: windowListView

        readonly property real availableH: Math.max(
            120,
            contentRoot.height - contentRoot.topBarHeight - contentRoot.dockHeight - 48
        )

        z: contentRoot.openProgress >= 0.99 ? 2 : 1
        anchors {
            left: parent.left
            right: parent.right
            top: topHeader.bottom
            topMargin: Math.max(8, Math.round((windowListView.availableH - windowListView.height) / 2))
        }
        spacing: contentRoot.spacing
        topMargin: 16
        bottomMargin: 16
        leftMargin: contentRoot.padding
        rightMargin: contentRoot.padding
        height: Math.min(contentHeight + topMargin + bottomMargin, windowListView.availableH)
        interactive: (height < contentHeight) && !contentRoot.draggingWindow
        clip: contentRoot.openProgress > 0.99 && !contentRoot.draggingWindow
        boundsBehavior: Flickable.StopAtBounds

        model: contentRoot.arrangedToplevels.length

        delegate: RowLayout {
            id: clientRow

            required property int index

            spacing: contentRoot.spacing
            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined

            Repeater {
                model: ScriptModel {
                    objectProp: "address"
                    values: contentRoot.arrangedToplevels[clientRow.index] ?? []
                }

                delegate: Item {
                    id: clientGridArea

                    required property int index
                    required property var modelData

                    readonly property size scaledSize: contentRoot.scaleWindow(
                        clientGridArea.modelData,
                        contentRoot.maxWindowWidth,
                        contentRoot.maxWindowHeight
                    )

                    implicitWidth: Math.max(150, Math.round(scaledSize.width))
                    implicitHeight: Math.round(scaledSize.height) + windowItem.headerHeight

                    TaskViewWindow {
                        id: windowItem

                        z: windowItem.Drag.active ? 3 : 1
                        opacity: motion.running ? motion.fade : 1
                        services: contentRoot.services
                        theme: contentRoot.theme
                        toplevel: clientGridArea.modelData
                        panelVisible: contentRoot.panelVisible
                        selected: contentRoot.visibleToplevels[contentRoot.sel]?.address === clientGridArea.modelData.address
                        previewSize: clientGridArea.scaledSize
                        droppable: contentRoot.hoveredWorkspace !== null
                        x: dragHandler.active ? dragHandler.xAxis.activeValue : 0
                        y: dragHandler.active ? dragHandler.yAxis.activeValue : 0

                        Drag.active: dragHandler.active
                        Drag.hotSpot.x: windowItem.width / 2
                        Drag.hotSpot.y: windowItem.height / 2

                        DragHandler {
                            id: dragHandler

                            property point last

                            target: null
                            onCentroidChanged: {
                                if (dragHandler.active)
                                    dragHandler.last = dragHandler.centroid.scenePosition;
                            }
                            onActiveChanged: {
                                contentRoot.draggingWindow = dragHandler.active;
                                const beyond = dragHandler.active ? "" : contentRoot.screenAt(dragHandler.last.x, dragHandler.last.y);
                                if (beyond !== "" && windowItem.address !== "") {
                                    contentRoot.services.wm.moveWindowToScreen(windowItem.address, beyond);
                                    return;
                                }
                                if (!dragHandler.active && contentRoot.hoveredWorkspace !== null) {
                                    if (contentRoot.hoveredWorkspace.newWorkspace) {
                                        if (windowItem.address !== "")
                                            contentRoot.services.wm.moveWindowToNewDesktop(windowItem.address, contentRoot.screenName);
                                        return;
                                    }
                                    const targetWs = Number(contentRoot.hoveredWorkspace.workspace) || 0;
                                    const curWs = Number(windowItem.toplevel?.workspaceId) || 0;
                                    if (targetWs > 0 && targetWs !== curWs && windowItem.address !== "")
                                        contentRoot.services.wm.moveWindowToWorkspace(windowItem.address, targetWs);
                                }
                            }
                        }

                        onActivateRequested: contentRoot.enter(windowItem.toplevel)
                    }
                }
            }
        }
    }

    // Bottom floating workspace dock
    Rectangle {
        id: wsDock

        z: contentRoot.openProgress >= 0.99 ? 1 : 2
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: Math.max(12, Math.round(contentRoot.padding * 0.6))
            rightMargin: Math.max(12, Math.round(contentRoot.padding * 0.6))
            bottomMargin: 16
        }
        transform: Translate {
            y: (1 - contentRoot.openProgress) * (wsDock.height + 32)
        }
        height: contentRoot.dockHeight
        radius: Theme.corner(44)
        color: Theme.surf("panels")
        border { width: 1; color: Theme.rim("panels") }

        MouseArea {
            anchors.fill: parent
            onClicked: event => event.accepted = true
        }

        ListView {
            id: workspaceListView

            anchors {
                top: parent.top
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                topMargin: 16
                bottomMargin: 16
            }
            flickableDirection: Flickable.HorizontalFlick
            orientation: ListView.Horizontal
            interactive: contentWidth + leftMargin + rightMargin > wsDock.width - 16
            width: Math.min(contentWidth + leftMargin + rightMargin, wsDock.width - 16)
            leftMargin: 8
            rightMargin: 8
            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds

            model: contentRoot.workspaceSlotCount

            delegate: TaskViewWorkspace {
                id: workspaceItem

                required property int index

                services: contentRoot.services
                theme: contentRoot.theme
                panelVisible: contentRoot.panelVisible
                readonly property var desktop: contentRoot.desktops[workspaceItem.index] ?? null
                readonly property bool elsewhere: (workspaceItem.desktop?.screen ?? contentRoot.screenName) !== contentRoot.screenName

                workspace: workspaceItem.desktop?.id ?? 0
                number: workspaceItem.desktop?.number ?? 0
                name: workspaceItem.desktop?.name ?? ""
                screenLabel: contentRoot.allScreens && !workspaceItem.newWorkspace ? workspaceItem.desktop?.screen ?? "" : ""
                canClose: contentRoot.desktops.filter(d => d.screen === workspaceItem.desktop?.screen).length > 1
                onCloseRequested: contentRoot.services.wm.closeDesktop(workspaceItem.workspace, workspaceItem.desktop?.screen ?? contentRoot.screenName)
                onRenamed: name => contentRoot.services.wm.renameDesktop(workspaceItem.workspace, name)
                isActiveWorkspace: workspaceItem.workspace > 0 && workspaceItem.workspace === (workspaceItem.elsewhere ? contentRoot.services.wm.activeWorkspaceFor(workspaceItem.desktop.screen) : contentRoot.activeWorkspaceId)
                newWorkspace: workspaceItem.index >= contentRoot.desktops.length
                droppable: contentRoot.hoveredWorkspace === workspaceItem
                screenWidth: contentRoot.screenWidth
                screenHeight: contentRoot.screenHeight
                cardHeight: workspaceListView.height
                cardWidth: {
                    const count = Math.max(1, contentRoot.workspaceSlotCount);
                    const avail = Math.max(124, wsDock.width - 32 - (count - 1) * 10);
                    return Math.max(124, Math.min(220, Math.floor(avail / count)));
                }
                workspaceToplevels: workspaceItem.newWorkspace ? [] : contentRoot.toplevelsForWorkspace(workspaceItem.workspace)

                z: deskDrag.active ? 5 : 0
                transform: Translate {
                    x: deskDrag.active ? deskDrag.xAxis.activeValue : 0
                    y: deskDrag.active ? deskDrag.yAxis.activeValue : 0
                }

                // A whole desktop to another screen: beyond the edge, or onto a desktop of that screen
                DragHandler {
                    id: deskDrag

                    property point last

                    enabled: contentRoot.manyScreens && !workspaceItem.newWorkspace
                    target: null
                    onCentroidChanged: {
                        if (deskDrag.active)
                            deskDrag.last = deskDrag.centroid.scenePosition;
                    }
                    onActiveChanged: {
                        if (deskDrag.active)
                            return;
                        let to = contentRoot.screenAt(deskDrag.last.x, deskDrag.last.y);
                        if (to === "") {
                            const at = workspaceListView.mapFromItem(null, deskDrag.last.x, deskDrag.last.y);
                            const i = workspaceListView.indexAt(at.x + workspaceListView.contentX, at.y + workspaceListView.contentY);
                            to = contentRoot.desktops[i]?.screen ?? "";
                        }
                        if (to !== "" && to !== (workspaceItem.desktop?.screen ?? contentRoot.screenName))
                            contentRoot.services.wm.moveDesktopToScreen(workspaceItem.workspace, to);
                    }
                }

                DropArea {
                    anchors.fill: parent
                    onEntered: contentRoot.hoveredWorkspace = workspaceItem
                    onExited: {
                        if (contentRoot.hoveredWorkspace === workspaceItem)
                            contentRoot.hoveredWorkspace = null;
                    }
                }

                onClicked: {
                    if (workspaceItem.newWorkspace)
                        contentRoot.services.wm.newDesktop(contentRoot.screenName);
                    else
                        contentRoot.services.wm.focusWorkspace(workspaceItem.workspace, workspaceItem.desktop?.screen ?? contentRoot.screenName);
                    contentRoot.closeImmediately();
                }
            }
        }
    }
}
