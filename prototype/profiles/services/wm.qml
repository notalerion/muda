import QtQuick

QtObject {
    id: root

    property var workspaces: [1, 2, 3, 4, 5]
    property int activeWorkspaceId: 1
    property string focusedMonitor: ""
    // Canonical item shape: { address, title, appId, displayName, workspaceId, monitor,
    // isMinimized, activated, focusHistoryId, floating, pinned, x, y, width, height, wayland }
    property var toplevels: []

    function activeWorkspaceFor(screenName) {
        return activeWorkspaceId;
    }

    function focusWorkspace(wsId) {
        activeWorkspaceId = Number(wsId) || 1;
    }

    function focusWindow(addr) {}
    function restoreWindow(addr) {}
    function closeWindow(addr) {}
    function minimizeWindow(addr) {}
    function toggleMaximizeWindow(addr) {}
    function moveWindowToWorkspace(addr, wsId) {}
    function pinWindow(addr) {}
    function snapWindow(addr, zone) {}
    function showDesktop() {}
}
