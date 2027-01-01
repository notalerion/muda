pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false
    property bool listed: false // the windows are asked for without a style too
    readonly property bool lists: root.active || root.listed
    property var appsHost: null
    readonly property bool liveWindows: Hypr.liveWindows
    // How the compositor blurs behind the bar: "on", "low" (also behind very clear parts) or "off". See hypr/profiles/windows.lua
    property string barBlur: "on"

    property var placesSent: ({})

    // Where the buttons of the windows stand on a screen: [{ address, box: [x, y, width, height] }]
    function placeWindows(screenName: string, places: var): void {
        const rows = places.map(p => `["0x${String(p.address).replace(/^0x/i, "").toLowerCase()}"] = { ${p.box.join(", ")} }`);
        const lua = `{ ${rows.join(", ")} }`;
        if (root.placesSent[screenName] === lua)
            return;
        root.placesSent[screenName] = lua;
        const send = () => Hypr.extras.message(`eval require("hyprland.minimize").set_places(${Hypr.luaString(screenName)}, ${lua})`);
        send();
        Sent.hold(`places ${screenName}`, send);
    }

    function sendBarBlur(): void {
        Hypr.extras.message(`eval _G._muda_bar_blur = ${Hypr.luaString(root.barBlur)}; if _G._muda_bar_blur_apply then _G._muda_bar_blur_apply() end`);
    }

    onBarBlurChanged: {
        root.sendBarBlur();
        Sent.hold("barBlur", root.sendBarBlur);
    }
    onActiveChanged: {
        root.sendBarBlur();
        root._rebuildToplevels();
    }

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

    readonly property var _kept: ({ workspaces: [1] }) // no signal: written inside the binding that reads it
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
        const next = ids.length > 0 ? ids : [1];
        const prev = root._kept.workspaces;
        if (prev.length === next.length && prev.every((v, i) => v === next[i]))
            return prev;
        root._kept.workspaces = next;
        return next;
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

    readonly property bool windowLeaving: root.active && Hypr.windowLeaving

    property var toplevels: []
    property bool _topQueued: false

    function _scheduleToplevels(): void {
        if (!root.lists || root._topQueued)
            return;
        root._topQueued = true;
        Qt.callLater(root._rebuildToplevels);
    }

    function _sameToplevel(a, b): bool {
        return a.address === b.address && a.title === b.title && a.appId === b.appId
            && a.displayName === b.displayName && a.workspaceId === b.workspaceId
            && a.monitor === b.monitor && a.isMinimized === b.isMinimized
            && a.activated === b.activated && a.focusHistoryId === b.focusHistoryId
            && a.floating === b.floating && a.pinned === b.pinned && a.maximized === b.maximized
            && a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height
            && a.waits === b.waits && a.pictured === b.pictured && a.wayland === b.wayland;
    }

    function _rebuildToplevels(): void {
        root._topQueued = false;
        if (!root.lists) {
            if (root.toplevels.length > 0)
                root.toplevels = [];
            return;
        }
        const prev = root.toplevels;
        const prevByAddr = {};
        for (let i = 0; i < prev.length; i++)
            prevByAddr[prev[i].address] = prev[i];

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
            const addr = String(t.address ?? "");
            const next = {
                address: addr,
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
                waits: Array.from(ipc.tags ?? []).includes("muda-waits"),
                pictured: known?.drawn.whole ?? true,
                wayland: t.wayland ?? null
            };
            const old = prevByAddr[addr];
            out.push(old && root._sameToplevel(old, next) ? old : next);
        }

        if (prev.length === out.length && prev.every((v, i) => v === out[i]))
            return;
        root.toplevels = out;
    }

    readonly property Connections _hyprWatch: Connections {
        target: root.lists ? Hypr : null

        function onWindowFactsChanged(): void {
            root._scheduleToplevels();
        }
        function onActiveToplevelChanged(): void {
            root._scheduleToplevels();
        }
    }

    readonly property Connections _appsWatch: Connections {
        target: root.lists ? root.appsHost : null
        ignoreUnknownSignals: true

        function onIdentityRevisionChanged(): void {
            root._scheduleToplevels();
        }
    }

    readonly property Instantiator _topWatch: Instantiator {
        model: root.lists ? Hypr.toplevels : []
        onObjectAdded: root._scheduleToplevels()
        onObjectRemoved: root._scheduleToplevels()

        delegate: QtObject {
            id: topDel

            required property var modelData

            readonly property Connections winConn: Connections {
                target: topDel.modelData

                function onTitleChanged(): void {
                    root._scheduleToplevels();
                }
                function onActivatedChanged(): void {
                    root._scheduleToplevels();
                }
                function onWaylandChanged(): void {
                    root._scheduleToplevels();
                }
            }

            readonly property Connections wlConn: Connections {
                target: topDel.modelData?.wayland ?? null
                ignoreUnknownSignals: true

                function onActivatedChanged(): void {
                    root._scheduleToplevels();
                }
            }
        }
    }

    Component.onCompleted: root._rebuildToplevels()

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

    // by: 1 or -1. round: after the last one comes the first
    function stepDesktop(screenName, by, round) {
        const ids = root.desktopsFor(screenName).map(d => d.id);
        const at = ids.indexOf(root.activeWorkspaceFor(screenName));
        const next = round ? ids[(Math.max(0, at) + by + ids.length) % ids.length] : ids[at + by];
        if (next !== undefined)
            root.focusWorkspace(next, screenName);
    }

    function fullscreenOn(screenName) {
        return Hypr.monitors.values.find(m => m.name === screenName)?.activeWorkspace?.hasFullscreen ?? false;
    }

    function focusWindow(addr) {
        Hypr.focusWindow(String(addr ?? ""));
    }

    function bringWindow(addr) {
        Hypr.bringWindow(String(addr ?? ""));
    }

    // A press in a taskbar: the one in use is minimized, any other comes
    function pressWindow(addr) {
        Hypr.pressWindow(String(addr ?? ""));
    }

    function restoreWindow(addr) {
        Hypr.restoreWindow(String(addr ?? ""));
    }

    function minimizeWindow(addr) {
        Hypr.minimizeWindow(String(addr ?? ""));
    }

    function toggleMaximizeWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        const which = sel ? `, window = ${Hypr.luaString(sel)}` : "";
        Hypr.dispatch(`hl.dsp.window.fullscreen({ mode = "maximized"${which} })`);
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
        Hypr.extras.message(`eval local ok, s = pcall(require, "hyprland.snap"); if ok and s.snap_by_user then s.snap_by_user(${arg}) end`);
    }

    // One of the windows offered for the free part
    function pickSnapWindow(addr) {
        const sel = Hypr.windowAddress(addr);
        if (sel)
            Hypr.extras.message(`eval require("hyprland.snap").pick(${Hypr.luaString(sel)})`);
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
