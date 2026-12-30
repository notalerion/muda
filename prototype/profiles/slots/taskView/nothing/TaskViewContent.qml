// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Task View canvas: responsive window overview, drag-to-workspace,
// and bottom dot-matrix workspace dock.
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
    property real screenWidth: 1920
    property real screenHeight: 1080

    property bool draggingWindow: false
    property alias openProgress: motion.progress
    property var hoveredWorkspace: null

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

    function open(): void {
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

    Keys.onEscapePressed: contentRoot.closeRequested()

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

        DotMark {
            Layout.alignment: Qt.AlignVCenter
            dotColor: contentRoot.theme.fg
            centerColor: contentRoot.theme.accent
        }

        GlyphLabel {
            Layout.alignment: Qt.AlignVCenter
            text: contentRoot.tr("task view")
            px: 12
            color: contentRoot.theme.grey
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            radius: 11
            color: contentRoot.theme.s1
            border {
                width: 1
                color: contentRoot.theme.s3
            }
            implicitWidth: wsBadgeRow.implicitWidth + 16
            implicitHeight: 24

            Row {
                id: wsBadgeRow

                anchors.centerIn: parent
                spacing: 6

                GlyphLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: contentRoot.tr("ws")
                    px: 10
                    color: contentRoot.theme.grey
                }

                GlyphNum {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(contentRoot.desktops.find(d => d.id === contentRoot.activeWorkspaceId)?.number ?? 1).padStart(2, "0")
                    px: 15
                    color: contentRoot.theme.fg
                }
            }
        }

        Item {
            Layout.fillWidth: true
        }

        GlyphLabel {
            Layout.alignment: Qt.AlignVCenter
            text: contentRoot.visibleToplevels.length === 1
                ? contentRoot.tr("1 window")
                : `${contentRoot.visibleToplevels.length} ${contentRoot.tr("windows")}`
            px: 11
            color: contentRoot.theme.grey
        }

        Rectangle {
            visible: contentRoot.manyScreens
            Layout.alignment: Qt.AlignVCenter
            radius: 14
            color: scopeMa.containsMouse ? contentRoot.theme.s2 : contentRoot.theme.s1
            border {
                width: 1
                color: contentRoot.allScreens ? contentRoot.theme.fg : contentRoot.theme.s3
            }
            implicitWidth: scopeLabel.implicitWidth + 20
            implicitHeight: 28

            GlyphLabel {
                id: scopeLabel

                anchors.centerIn: parent
                text: contentRoot.allScreens ? contentRoot.tr("all screens") : contentRoot.tr("this screen")
                px: 10
                color: contentRoot.theme.fg
            }

            MouseArea {
                id: scopeMa

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: contentRoot.showScreens(contentRoot.allScreens ? "current" : "all")
            }
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            radius: 14
            color: escMa.containsMouse ? contentRoot.theme.fg : contentRoot.theme.s1
            border {
                width: 1
                color: escMa.containsMouse ? contentRoot.theme.fg : contentRoot.theme.s3
            }
            implicitWidth: escLabel.implicitWidth + 20
            implicitHeight: 28

            GlyphLabel {
                id: escLabel

                anchors.centerIn: parent
                text: `esc ${contentRoot.tr("close")}`
                px: 10
                color: escMa.containsMouse ? contentRoot.theme.ink : contentRoot.theme.fg
            }

            MouseArea {
                id: escMa

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: contentRoot.closeRequested()
            }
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

        GlyphNum {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "00"
            px: 64
            color: contentRoot.theme.grey
        }

        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            text: contentRoot.tr("no open windows on this workspace")
            px: 12
            color: contentRoot.theme.grey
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

                        onActivateRequested: {
                            if (windowItem.address !== "") {
                                if (windowItem.isMinimized)
                                    contentRoot.services.wm.restoreWindow(windowItem.address);
                                else
                                    contentRoot.services.wm.focusWindow(windowItem.address);
                            }
                            contentRoot.closeRequested();
                        }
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
        radius: 26
        color: contentRoot.theme.s1
        border {
            width: 1
            color: contentRoot.theme.s3
        }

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
                topMargin: 10
                bottomMargin: 10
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
