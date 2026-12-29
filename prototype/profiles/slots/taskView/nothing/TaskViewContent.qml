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
    property real openProgress: 0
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

    readonly property int workspaceSlotCount: {
        if (!contentRoot.panelVisible)
            return 0;
        const raw = contentRoot.services?.wm?.workspaces ?? [];
        let maxId = Math.max(1, contentRoot.activeWorkspaceId);
        for (let i = 0; i < raw.length; i++) {
            const entry = raw[i];
            const id = typeof entry === "object" && entry !== null ? Number(entry.id) : Number(entry);
            if (Number.isFinite(id) && id > maxId)
                maxId = id;
        }
        return maxId + 1;
    }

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
            if ((wsId === activeWs && onThisScreen) || (isMin && onThisScreen))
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
        closeAnim.stop();
        contentRoot.hoveredWorkspace = null;
        contentRoot.draggingWindow = false;
        windowListView.contentY = 0;
        contentRoot.openProgress = 0;
        openAnim.start();
        contentRoot.forceActiveFocus();
    }

    function close(): void {
        openAnim.stop();
        if (!closeAnim.running)
            closeAnim.start();
    }

    function closeImmediately(): void {
        openAnim.stop();
        closeAnim.stop();
        contentRoot.openProgress = 0;
        contentRoot.closeRequested();
        contentRoot.closed();
    }

    focus: true

    Component.onCompleted: {
        if (contentRoot.panelVisible)
            contentRoot.open();
    }

    Keys.onEscapePressed: contentRoot.closeRequested()

    NumberAnimation {
        id: openAnim

        target: contentRoot
        property: "openProgress"
        to: 1
        duration: 180
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: closeAnim

        NumberAnimation {
            target: contentRoot
            property: "openProgress"
            to: 0
            duration: 140
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: contentRoot.closed()
        }
    }

    // Solid monochrome Nothing scrim (no heavy blur)
    Rectangle {
        anchors.fill: parent
        opacity: contentRoot.openProgress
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
        opacity: contentRoot.openProgress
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
                    text: String(contentRoot.activeWorkspaceId).padStart(2, "0")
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
        opacity: contentRoot.openProgress
        spacing: 12

        GlyphNum {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "00"
            px: 64
            color: contentRoot.theme.mute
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
                        opacity: openAnim.running ? contentRoot.openProgress : 1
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

                            target: null
                            onActiveChanged: {
                                contentRoot.draggingWindow = dragHandler.active;
                                if (!dragHandler.active && contentRoot.hoveredWorkspace !== null) {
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
                workspace: workspaceItem.index + 1
                isActiveWorkspace: contentRoot.activeWorkspaceId === workspaceItem.workspace
                newWorkspace: workspaceItem.index === contentRoot.workspaceSlotCount - 1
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

                DropArea {
                    anchors.fill: parent
                    onEntered: contentRoot.hoveredWorkspace = workspaceItem
                    onExited: {
                        if (contentRoot.hoveredWorkspace === workspaceItem)
                            contentRoot.hoveredWorkspace = null;
                    }
                }

                onClicked: {
                    contentRoot.services.wm.focusWorkspace(workspaceItem.workspace);
                    contentRoot.closeImmediately();
                }
            }
        }
    }
}
