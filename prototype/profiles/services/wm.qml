import QtQuick

QtObject {
    id: root

    property var workspaces: [1]
    property int activeWorkspaceId: 1
    property string focusedMonitor: ""
    // Canonical item shape: { address, title, appId, displayName, workspaceId, monitor,
    // isMinimized, activated, focusHistoryId, floating, pinned, x, y, width, height, wayland }
    property var toplevels: []
    property bool windowLeaving: false

    property var desktopNames: ({})

    // Desktops of one screen: { id, number, name }. Show number or name, never the id
    function desktopsFor(screenName) {
        return workspaces.map((id, i) => ({ id: id, number: i + 1, name: desktopNames[id] ?? "", screen: String(screenName ?? "") }));
    }

    // How the screens share desktops: separate, linked, shared or main (desktops.lua)
    readonly property string desktopWay: "separate"

    // A window to the desktop shown on another screen, or a whole desktop there
    function moveWindowToScreen(addr, screenName) {}
    function moveDesktopToScreen(id, screenName) {}

    // On all desktops: one window, or all of its program
    function pinProgram(addr) {}
    function isProgramPinned(appId) {
        return false;
    }

    function refresh() {}

    function newDesktop(screenName) {
        const id = Math.max(0, ...workspaces) + 1;
        workspaces = [...workspaces, id];
        activeWorkspaceId = id;
    }

    function closeDesktop(id, screenName) {
        const at = workspaces.indexOf(id);
        if (at < 0 || workspaces.length < 2)
            return;
        const beside = workspaces[at - 1] ?? workspaces[at + 1];
        toplevels = toplevels.map(t => t.workspaceId === id ? Object.assign({}, t, { workspaceId: beside }) : t);
        workspaces = workspaces.filter(w => w !== id);
        if (activeWorkspaceId === id)
            activeWorkspaceId = beside;
    }

    function renameDesktop(id, name) {
        desktopNames = Object.assign({}, desktopNames, { [id]: name });
    }

    function moveWindowToNewDesktop(addr, screenName) {}

    function activeWorkspaceFor(screenName) {
        return activeWorkspaceId;
    }

    function focusWorkspace(wsId) {
        activeWorkspaceId = Number(wsId) || 1;
    }

    function focusWindow(addr) {}
    function bringWindow(addr) {}
    function pressWindow(addr) {}
    function restoreWindow(addr) {}
    function closeWindow(addr) {}
    function minimizeWindow(addr) {}
    function toggleMaximizeWindow(addr) {}
    function moveWindowToWorkspace(addr, wsId) {}
    function pinWindow(addr) {}
    function snapWindow(addr, zone) {}
    function pickSnapWindow(addr) {}
    property bool arranged: false
    function arrange(how, screenName) { arranged = how !== "undo"; }
    function showDesktop() {}
}
