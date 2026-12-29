pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false
    property var appsHost: null

    // Hyprland Lua workspaces may report id == -1 while address holds the positive workspace number.
    function wsNumber(ws, fallbackIpcWs) {
        const byId = Number(ws?.id);
        if (byId > 0)
            return byId;
        const byAddr = Number(ws?.address);
        if (byAddr > 0)
            return byAddr;
        const byName = Number(ws?.name);
        if (byName > 0)
            return byName;
        const ipcId = Number(fallbackIpcWs?.id);
        if (ipcId > 0)
            return ipcId;
        const ipcName = Number(fallbackIpcWs?.name);
        if (ipcName > 0)
            return ipcName;
        return 0;
    }

    readonly property var workspaces: {
        if (!root.active)
            return [];
        const ids = [];
        for (const w of Hypr.workspaces.values) {
            if (!w || Hypr.isSpecialWorkspace(w))
                continue;
            const id = wsNumber(w, w.lastIpcObject);
            if (id > 0 && !ids.includes(id))
                ids.push(id);
        }
        ids.sort((a, b) => a - b);
        return ids.length > 0 ? ids : [1];
    }

    readonly property int activeWorkspaceId: root.active && Hypr.activeWsNumber > 0 ? Hypr.activeWsNumber : 1
    readonly property string focusedMonitor: root.active ? (Hypr.focusedMonitor?.name ?? "") : ""

    readonly property var toplevels: {
        if (!root.active)
            return [];
        const out = [];
        for (const t of Hypr.toplevels.values) {
            if (!t || Hypr.isToplevelIgnored(t))
                continue;
            const ipc = t.lastIpcObject ?? ({});
            const at = Array.isArray(ipc.at) ? ipc.at : [0, 0];
            const sz = Array.isArray(ipc.size) ? ipc.size : [0, 0];
            const appId = String(ipc.class ?? "");
            const ident = (root.appsHost && typeof root.appsHost.identity === "function")
                ? root.appsHost.identity(appId)
                : null;
            out.push({
                address: String(t.address ?? ""),
                title: String(t.title ?? ipc.title ?? ""),
                appId: appId,
                displayName: ident ? ident.name : appId,
                workspaceId: wsNumber(t.workspace, ipc.workspace),
                monitor: String(t.monitor?.name ?? ""),
                isMinimized: Hypr.isMinimized(t),
                activated: Boolean(Hypr.activeToplevel === t || t.activated || t.wayland?.activated),
                focusHistoryId: Number(ipc.focusHistoryID ?? -1),
                floating: Boolean(ipc.floating),
                pinned: Boolean(ipc.pinned),
                x: Number(at[0]) || 0,
                y: Number(at[1]) || 0,
                width: Number(sz[0]) || 0,
                height: Number(sz[1]) || 0,
                wayland: t.wayland ?? null
            });
        }
        return out;
    }

    function activeWorkspaceFor(screenName) {
        if (screenName) {
            const mon = Hypr.monitors.values.find(m => m.name === screenName);
            const id = wsNumber(mon?.activeWorkspace, mon?.lastIpcObject?.activeWorkspace);
            if (id > 0)
                return id;
        }
        return activeWorkspaceId;
    }

    function focusWorkspace(wsId, monName) {
        Hypr.focusWorkspace(wsId, monName ?? "");
    }

    function focusWindow(addr) {
        Hypr.focusWindow(String(addr ?? ""));
    }

    function restoreWindow(addr) {
        Hypr.restoreWindow(String(addr ?? ""));
    }

    function minimizeWindow(addr) {
        Hypr.minimizeWindow(String(addr ?? ""));
    }

    function toggleMaximizeWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.dispatch(`hl.dsp.window.fullscreen({ mode = "maximized", window = ${Hypr.luaString(sel)} })`);
    }

    function closeWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.dispatch(`hl.dsp.window.close({ window = ${Hypr.luaString(sel)} })`);
    }

    function moveWindowToWorkspace(addr, wsId) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.dispatch(`hl.dsp.window.move({ workspace = ${Hypr.luaString(String(wsId))}, window = ${Hypr.luaString(sel)}, follow = false })`);
    }

    function pinWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.dispatch(`hl.dsp.window.pin({ window = ${Hypr.luaString(sel)} })`);
    }

    function snapWindow(addr, zone) {
        const z = String(zone ?? "").trim();
        if (!z)
            return;
        const sel = Hypr.windowAddress(addr);
        const arg = sel ? `${Hypr.luaString(z)}, ${Hypr.luaString(sel)}` : Hypr.luaString(z);
        Hypr.extras.message(`eval local ok, s = pcall(require, "hyprland.snap"); if ok and s.snap_zone_to_window then s.snap_zone_to_window(${arg}) end`);
    }

    // All windows away, and back the second time (Super+D)
    function showDesktop() {
        Hypr.extras.message('eval local ok, f = pcall(require, "hyprland.floating"); if ok and f.show_desktop then f.show_desktop() end');
    }
}
