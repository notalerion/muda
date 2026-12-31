// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// The task view without a look: what it shows, what a drop does. services.overview knows the rules.
import QtQuick

PanelView {
    id: root

    required property var services
    required property ListView list
    property string screenName: ""
    property bool panelVisible: true
    property real screenWidth: 1920
    property real screenHeight: 1080

    property real padding: 0
    property real spacing: 0
    property real maxWindowWidth: root.room
    property real maxWindowHeight: 200
    property size smallestWindow: Qt.size(138, 90)
    readonly property real room: Math.max(200, root.width - root.padding * 2)

    property bool draggingWindow: false
    property QtObject hoveredWorkspace: null
    property int chosen: -1
    property string chosenAddress: ""
    readonly property real openProgress: root.motion.progress

    readonly property var overview: root.services.overview
    readonly property var desktops: root.panelVisible ? root.overview.desktops(root.screenName) : []
    readonly property var slots: root.panelVisible ? [...root.desktops, { id: "new" }] : []
    readonly property int workspaceSlotCount: root.slots.length
    readonly property var visibleToplevels: root.panelVisible ? root.overview.windows(root.screenName) : []
    readonly property var arrangedToplevels: root.arrange(root.maxWindowHeight)

    function arrange(maxHeight: real): var {
        return root.overview.rows(root.visibleToplevels, w => root.scaleWindow(w, maxHeight).width, root.spacing, root.room);
    }

    function scaleWindow(win: var, maxHeight: real): size {
        return root.overview.scaled(win, Qt.size(root.maxWindowWidth, maxHeight), root.smallestWindow);
    }

    function enterWindow(win: var): void {
        const address = String(win?.address ?? "");
        if (address !== "" && win.isMinimized)
            root.services.wm.restoreWindow(address);
        else if (address !== "")
            root.services.wm.focusWindow(address);
        root.closeRequested();
    }

    function enterDesktop(desktop: var): void {
        root.overview.enterDesktop(desktop, root.screenName);
        root.motion.reset();
        root.closeRequested();
    }

    function leaveDesktop(desk: QtObject): void {
        if (root.hoveredWorkspace === desk)
            root.hoveredWorkspace = null;
    }

    function dropWindow(win: var, at: point): void {
        root.overview.dropWindow(win, root.screenName, at, root.hoveredWorkspace);
    }

    function dropDesktop(desktop: var, at: point, tiles: ListView): void {
        const on = tiles.mapFromItem(null, at.x, at.y);
        const under = tiles.indexAt(on.x + tiles.contentX, on.y + tiles.contentY);
        root.overview.dropDesktop(desktop, root.screenName, at, root.desktops[under] ?? null);
    }

    function isChosen(win: var): bool {
        return root.chosenAddress !== "" && root.chosenAddress === win.address;
    }

    function choose(at: int): void {
        root.chosen = at;
        root.chosenAddress = root.visibleToplevels[at]?.address ?? "";
    }

    function chooseAgain(): void {
        const at = root.visibleToplevels.findIndex(w => w.address === root.chosenAddress);
        root.choose(at < 0 ? Math.min(root.chosen, root.visibleToplevels.length - 1) : at);
    }

    function step(by: int): void {
        const n = root.visibleToplevels.length;
        if (n > 0)
            root.choose(root.chosen < 0 ? (by > 0 ? 0 : n - 1) : (root.chosen + by + n) % n);
        root.follow();
    }

    function stepRow(by: int): void {
        const rows = root.arrangedToplevels;
        const at = root.rowOfChosen();
        if (root.chosen < 0 || !rows[at.row + by])
            return root.chosen < 0 ? root.step(by) : undefined;
        root.choose(rows.slice(0, at.row + by).reduce((n, r) => n + r.length, 0) + Math.min(at.col, rows[at.row + by].length - 1));
        root.follow();
    }

    function rowOfChosen(): var {
        let left = root.chosen;
        for (let row = 0; row < root.arrangedToplevels.length; row++) {
            if (left < root.arrangedToplevels[row].length)
                return { row: row, col: left };
            left -= root.arrangedToplevels[row].length;
        }
        return { row: 0, col: 0 };
    }

    function follow(): void {
        if (root.chosen >= 0)
            root.list.positionViewAtIndex(root.rowOfChosen().row, ListView.Contain);
    }

    onOpening: {
        root.choose(-1);
        root.list.contentY = 0;
        root.services.wm.refresh();
        root.hoveredWorkspace = null;
        root.draggingWindow = false;
    }
    onVisibleToplevelsChanged: root.chooseAgain()
    Keys.onPressed: event => {
        const key = event.key;
        const win = root.visibleToplevels[root.chosen] ?? null;
        if (key === Qt.Key_Right || key === Qt.Key_Tab)
            root.step(1);
        else if (key === Qt.Key_Left || key === Qt.Key_Backtab)
            root.step(-1);
        else if (key === Qt.Key_Down || key === Qt.Key_Up)
            root.stepRow(key === Qt.Key_Down ? 1 : -1);
        else if (win && (key === Qt.Key_Return || key === Qt.Key_Enter))
            root.enterWindow(win);
        else if (win && key === Qt.Key_Delete)
            root.services.wm.closeWindow(win.address);
        else
            return;
        event.accepted = true;
    }
}
