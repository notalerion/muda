// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewContent.qml & window-layout.js), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Rectangle {
    id: contentRoot

    required property var services
    property string screenName: ""
    property bool panelVisible: true
    property real screenWidth: 1920
    property real screenHeight: 1080

    property bool draggingWindow: false
    property real openProgress: 0
    property var hoveredWorkspace: null

    signal closeRequested()
    signal closed()

    readonly property real padding: Math.min(52, Math.max(16, Math.round(contentRoot.width * 0.04)))
    readonly property real spacing: 20
    readonly property real maxWindowHeight: Math.min(290, Math.max(160, Math.round((contentRoot.height - wsBorder.implicitHeight - 80) * 0.45)))
    readonly property real maxWindowWidth: Math.min(738, Math.max(220, contentRoot.width - contentRoot.padding * 2))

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
        const maxRowWidth = Math.max(220, contentRoot.width - contentRoot.padding * 2);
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

    function scaleWindow(win, maxW, maxH) {
        const w = Number(win?.width) > 0 ? Number(win.width) : maxW;
        const h = Number(win?.height) > 0 ? Number(win.height) : maxH;
        const scale = Math.min(maxW / w, maxH / h);
        return Qt.size(Math.max(138, Math.round(w * scale)), Math.max(90, Math.round(h * scale)));
    }

    function toplevelsForWorkspace(wsId) {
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

    color: "transparent"
    focus: true

    Component.onCompleted: {
        if (contentRoot.panelVisible)
            contentRoot.open();
    }

    Keys.onEscapePressed: contentRoot.closeRequested()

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

    // Blurred wallpaper instead of the live windows. Blurred at an eighth of the size, so it costs little.
    Rectangle {
        anchors.fill: parent
        opacity: contentRoot.openProgress
        color: Looks.colors.bg0Base

        Item {
            visible: contentRoot.panelVisible
            width: parent.width / 8
            height: parent.height / 8
            scale: 8
            transformOrigin: Item.TopLeft
            clip: true

            Image {
                id: backdrop

                anchors.fill: parent
                visible: false
                asynchronous: true
                cache: true
                source: contentRoot.panelVisible ? String(contentRoot.services?.wallpaper?.current ?? "") : ""
                sourceSize.height: 240
                fillMode: Image.PreserveAspectCrop
            }

            MultiEffect {
                anchors.fill: parent
                visible: contentRoot.panelVisible && backdrop.status === Image.Ready
                source: backdrop
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 16
            }
        }

        Rectangle {
            anchors.fill: parent
            color: ColorUtils.transparentize(Looks.colors.bg0Base, 0.65)
        }
    }

    MouseArea {
        z: 0
        anchors.fill: parent
        onClicked: contentRoot.closeRequested()
    }

    WText {
        z: 1
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -(wsBorder.implicitHeight + 16) / 2
        }
        visible: contentRoot.visibleToplevels.length === 0
        opacity: contentRoot.openProgress
        text: contentRoot.services.i18n.tr("No open windows on this desktop")
        color: Looks.colors.subfg
        font.pixelSize: Looks.font.pixelSize.larger
    }

    WListView {
        id: windowListView

        z: contentRoot.openProgress >= 0.99 ? 2 : 1
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            topMargin: Math.max(0, (contentRoot.height - (wsBorder.implicitHeight + 16) - height) / 2)
        }
        spacing: contentRoot.spacing
        topMargin: contentRoot.padding
        bottomMargin: contentRoot.padding
        leftMargin: contentRoot.padding
        rightMargin: contentRoot.padding
        height: Math.min(contentHeight + topMargin + bottomMargin, Math.max(120, contentRoot.height - (wsBorder.implicitHeight + 16)))
        interactive: (height < contentHeight) && !contentRoot.draggingWindow
        clip: contentRoot.openProgress > 0.99 && !contentRoot.draggingWindow

        model: contentRoot.arrangedToplevels.length

        MouseArea {
            z: -1
            anchors.fill: parent
            onClicked: contentRoot.closeRequested()
        }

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

                    implicitWidth: Math.max(138, Math.round(scaledSize.width))
                    implicitHeight: Math.round(scaledSize.height) + windowItem.titleBarImplicitHeight

                    TaskViewWindow {
                        id: windowItem

                        z: windowItem.Drag.active ? 2 : 1
                        opacity: openAnim.running ? contentRoot.openProgress : 1
                        services: contentRoot.services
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

    Rectangle {
        id: wsBorder

        z: contentRoot.openProgress >= 0.99 ? 1 : 2
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 8
            rightMargin: 8
            bottomMargin: 8
        }
        transform: Translate {
            y: (1 - contentRoot.openProgress) * (wsBorder.implicitHeight + 16)
        }
        border {
            color: Looks.colors.bg2Border
            width: 1
        }
        radius: Looks.radius.large
        color: "transparent"
        implicitHeight: wsBg.implicitHeight + border.width * 2

        Rectangle {
            id: wsBg

            anchors {
                fill: parent
                margins: wsBorder.border.width
            }
            radius: Math.max(0, wsBorder.radius - wsBorder.border.width)
            color: Looks.colors.bgPanelFooterBackground
            implicitHeight: 174

            WListView {
                id: workspaceListView

                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                    topMargin: 5
                    bottomMargin: 5
                }
                flickableDirection: Flickable.HorizontalFlick
                orientation: ListView.Horizontal
                interactive: contentWidth + leftMargin + rightMargin > wsBg.width
                width: Math.min(contentWidth + leftMargin + rightMargin, wsBg.width)
                leftMargin: 5
                rightMargin: 5
                clip: true
                spacing: 4

                model: IndexModel {
                    id: workspaceIndexModel

                    count: contentRoot.workspaceSlotCount
                }

                delegate: TaskViewWorkspace {
                    id: workspaceItem

                    required property int index

                    services: contentRoot.services
                    panelVisible: contentRoot.panelVisible
                    workspace: workspaceItem.index + 1
                    isActiveWorkspace: contentRoot.activeWorkspaceId === workspaceItem.workspace
                    newWorkspace: workspaceItem.index === workspaceIndexModel.count - 1
                    droppable: contentRoot.hoveredWorkspace === workspaceItem
                    screenWidth: contentRoot.screenWidth
                    screenHeight: contentRoot.screenHeight
                    cardWidth: {
                        const count = Math.max(1, workspaceIndexModel.count);
                        const avail = Math.max(132, wsBg.width - 10 - (count - 1) * 4);
                        return Math.max(132, Math.min(244, Math.floor(avail / count)));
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
}
