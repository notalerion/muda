// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// The task view without a look: what it shows, what a drop does. services.overview knows the rules.
import QtQuick

PanelView {
    id: root

    required property var services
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
    property var hoveredWorkspace: null
    readonly property real openProgress: root.motion.progress

    readonly property var overview: root.services.overview
    readonly property var desktops: root.panelVisible ? root.overview.desktops(root.screenName) : []
    readonly property int workspaceSlotCount: root.panelVisible ? root.desktops.length + 1 : 0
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

    function leaveDesktop(tile: Item): void {
        if (root.hoveredWorkspace === tile)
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

    onOpening: {
        root.services.wm.refresh();
        root.hoveredWorkspace = null;
        root.draggingWindow = false;
    }
}
