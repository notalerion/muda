// SPDX-License-Identifier: GPL-3.0-or-later
// The task view behind its picture: which desktops and windows it shows, their rows, and what a drop does. A style draws it.
// Same file in shell/profiles/services and prototype/profiles/services.
// New: looked at wm.qml, which tells what is there and moves it; what belongs into this view stood in each style.
import QtQuick
import Quickshell
import "rows.js" as Rows

QtObject {
    id: root

    property var wm: null
    property var multitasking: null

    readonly property bool manyScreens: Quickshell.screens.length > 1
    readonly property bool allScreens: root.manyScreens && root.multitasking?.get("taskViewScreens") === "all"

    function showScreens(which: string): void {
        root.multitasking?.set("taskViewScreens", which);
    }

    function desktops(screenName: string): var {
        if (!root.allScreens || root.wm.desktopWay === "linked" || root.wm.desktopWay === "shared")
            return root.wm.desktopsFor(screenName);
        const others = Quickshell.screens.map(s => s.name).filter(n => n !== screenName);
        return [].concat(...[screenName, ...others].map(n => [...root.wm.desktopsFor(n)]));
    }

    function isShown(desktop: var): bool {
        return Boolean(desktop) && desktop.id === root.wm.activeWorkspaceFor(desktop.screen);
    }

    function isLast(desktop: var, among: var): bool {
        return among.filter(d => d.screen === desktop?.screen).length <= 1;
    }

    function windows(screenName: string): var {
        const desktopOf = monitor => root.wm.activeWorkspaceFor(root.allScreens && monitor ? monitor : screenName);
        return root.wm.toplevels.filter(w => w && (w.isMinimized || Number(w.workspaceId) === desktopOf(w.monitor)));
    }

    function windowsOn(desktopId: int): var {
        return root.wm.toplevels.filter(w => w && !w.isMinimized && Number(w.workspaceId) === desktopId);
    }

    // largest, smallest: Qt.size
    function scaled(window: var, largest: size, smallest: size): size {
        const width = Number(window?.width) || largest.width;
        const height = Number(window?.height) || largest.height;
        const by = Math.min(largest.width / width, largest.height / height);
        return Qt.size(Math.max(smallest.width, Math.round(width * by)), Math.max(smallest.height, Math.round(height * by)));
    }

    function rows(windows: var, widthOf: var, spacing: real, room: real): var {
        return Rows.wrap(windows, widthOf, spacing, room);
    }

    // The other screen under a point of this one, "" on this one and where there is none
    function screenAt(screenName: string, at: point): string {
        const here = Quickshell.screens.find(s => s.name === screenName);
        if (!here || (at.x >= 0 && at.y >= 0 && at.x < here.width && at.y < here.height))
            return "";
        const x = here.x + at.x;
        const y = here.y + at.y;
        return Quickshell.screens.find(s => s !== here && x >= s.x && y >= s.y && x < s.x + s.width && y < s.y + s.height)?.name ?? "";
    }

    // onto: null, or { workspace, newWorkspace } of the desktop under the pointer
    function dropWindow(window: var, screenName: string, at: point, onto: var): void {
        const address = String(window?.address ?? "");
        if (address === "")
            return;
        const beyond = root.screenAt(screenName, at);
        if (beyond !== "")
            root.wm.moveWindowToScreen(address, beyond);
        else if (onto?.newWorkspace)
            root.wm.moveWindowToNewDesktop(address, screenName);
        else if (onto?.workspace > 0 && onto.workspace !== Number(window.workspaceId))
            root.wm.moveWindowToWorkspace(address, onto.workspace);
    }

    // onto: the desktop under the pointer, or null
    function dropDesktop(desktop: var, screenName: string, at: point, onto: var): void {
        const to = root.screenAt(screenName, at) || (onto?.screen ?? "");
        if (to !== "" && to !== desktop.screen)
            root.wm.moveDesktopToScreen(desktop.id, to);
    }

    function enterDesktop(desktop: var, screenName: string): void {
        if (desktop)
            root.wm.focusWorkspace(desktop.id, desktop.screen);
        else
            root.wm.newDesktop(screenName);
    }
}
