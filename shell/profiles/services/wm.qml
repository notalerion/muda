pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false
    property var appsHost: null
    // How the compositor blurs behind the bar: "on", "low" (also behind very clear parts) or "off". See hypr/profiles/windows.lua
    property string barBlur: "on"
    readonly property Connections barBlurAgain: Connections {
        target: Hypr

        // A reload of the compositor forgets it
        function onConfigReloaded(): void {
            root.sendBarBlur();
        }
    }

    function sendBarBlur(): void {
        if (root.active)
            Hypr.extras.message(`eval _G._muda_bar_blur = ${Hypr.luaString(root.barBlur)}; if _G._muda_bar_blur_apply then _G._muda_bar_blur_apply() end`);
    }

    onBarBlurChanged: root.sendBarBlur()
    onActiveChanged: root.sendBarBlur()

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

    // Desktops of one screen: { id, number, name }. Show number or name, never the id
    function desktopsFor(screenName) {
        return root.active ? Hypr.desktopsOn(String(screenName ?? "")) : [];
    }

    // How the screens share desktops: separate, linked, shared or main (desktops.lua)
    readonly property string desktopWay: Hypr.desktopState.way ?? "separate"

    // A window to the desktop shown on another screen, or a whole desktop there
    function moveWindowToScreen(addr, screenName) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.desktopCall("window_to_screen", sel, String(screenName));
    }
    function moveDesktopToScreen(id, screenName) {
        Hypr.desktopCall("send", Number(id), String(screenName));
    }

    // On all desktops: one window, or all of its program
    function pinProgram(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.extras.message(`eval require("hyprland.desktops").pin(${Hypr.luaString(sel)}, true)`);
    }
    function isProgramPinned(appId) {
        return Boolean(Hypr.desktopState.sticky?.[appId]);
    }

    // Places and sizes of the windows as they are now
    function refresh() {
        Hypr.refreshWindows();
    }

    function newDesktop(screenName) {
        Hypr.desktopCall("new", String(screenName ?? ""));
    }

    function closeDesktop(id, screenName) {
        Hypr.desktopCall("close", Number(id), String(screenName ?? ""));
    }

    function renameDesktop(id, name) {
        Hypr.desktopCall("rename", Number(id), String(name ?? ""));
    }

    function moveWindowToNewDesktop(addr, screenName) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.extras.message(`eval require("hyprland.desktops").move("new", { window = ${Hypr.luaString(sel)}, screen = ${Hypr.luaString(String(screenName ?? ""))} })`);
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
            const known = Hypr.windowFacts[t.address];
            const ipc = known?.ipc ?? ({});
            const at = ipc.at ?? [0, 0] // a list of Qt, not an Array;
            const sz = ipc.size ?? [0, 0];
            const appId = String(ipc.class ?? "");
            const ident = (root.appsHost && typeof root.appsHost.identity === "function")
                ? root.appsHost.identity(appId)
                : null;
            out.push({
                address: String(t.address ?? ""),
                title: String(t.title ?? ipc.title ?? ""),
                appId: appId,
                displayName: ident ? ident.name : appId,
                workspaceId: wsNumber(known?.workspace, ipc.workspace),
                monitor: String(known?.monitor ?? ""),
                isMinimized: Hypr.isMinimized(t),
                activated: Boolean(Hypr.activeToplevel === t || t.activated || t.wayland?.activated),
                focusHistoryId: Number(ipc.focusHistoryID ?? -1),
                floating: Boolean(ipc.floating),
                pinned: Boolean(ipc.pinned),
                maximized: Number(ipc.fullscreen) === 1,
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
        Hypr.desktopCall("focus_id", Number(wsId), String(monName ?? ""));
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
            Hypr.desktopCall("move_id", sel, Number(wsId));
    }

    function pinWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.desktopCall("pin", sel);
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
    // The last arranging can be undone
    property bool arranged: false

    // how: a function of hypr/hyprland/arrange.lua
    function arrange(how, screenName) {
        if (!["cascade", "stacked", "side_by_side", "undo"].includes(how))
            return;
        root.arranged = how !== "undo";
        Hypr.extras.message(`eval require("hyprland.arrange").${how}(${Hypr.luaString(String(screenName))})`);
    }

    function showDesktop() {
        Hypr.extras.message('eval local ok, f = pcall(require, "hyprland.floating"); if ok and f.show_desktop then f.show_desktop() end');
    }
}
