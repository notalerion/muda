pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc

Singleton {
    id: root

    readonly property var toplevels: Hyprland.toplevels
    readonly property var workspaces: Hyprland.workspaces
    readonly property var monitors: Hyprland.monitors

    readonly property HyprlandWorkspace focusedWorkspace: Hyprland.focusedWorkspace
    readonly property HyprlandMonitor focusedMonitor: Hyprland.focusedMonitor
    readonly property int activeWsNumber: Math.max(0, Number(focusedWorkspace?.address) || 0)
    readonly property HyprlandToplevel activeToplevel: {
        const t = Hyprland.activeToplevel;
        return isSpecialWorkspace(t?.workspace ?? null) || focusedWorkspace?.toplevels.values.length > 0 ? t : null;
    }

    // Hyprland 0.57.2 ends the shell when a frame of a closed window is asked for, and a live picture asks at every redraw:
    // https://github.com/quickshell-mirror/quickshell/issues/1481. True again with the release that has
    // https://github.com/hyprwm/Hyprland/pull/17205
    readonly property bool liveWindows: false

    readonly property var keyboard: extras.keyboards.find(kb => kb.main) ?? null
    readonly property var keyboardWithLayout: {
        const real = kb => !kb.name.startsWith("hl-virtual-keyboard");
        return extras.keyboards.find(kb => kb.main && real(kb)) ?? extras.keyboards.find(real) ?? null;
    }
    readonly property bool capsLock: keyboard?.capsLock ?? false
    readonly property bool numLock: keyboard?.numLock ?? false
    readonly property string defaultKbLayout: keyboardWithLayout?.layout.split(",")[0] ?? "??"
    readonly property string kbLayoutFull: keyboardWithLayout?.active_keymap ?? Tr.trCtx("Unknown", "keyboard layout")
    readonly property string kbLayout: keyboardWithLayout?.layout.split(/\s*,\s*/)[keyboardWithLayout.active_layout_index] || defaultKbLayout || "??"

    readonly property alias extras: extras
    readonly property alias options: extras.options

    readonly property HyprlandWorkspace focusedSpecialWorkspace: specialWorkspaceFor(focusedMonitor)
    property HyprlandWorkspace lastSpecialWorkspace

    signal configReloaded
    signal screensChanged
    signal screensPlaced
    signal told(topic: string, text: string)

    function dispatch(request: string): void {
        Hyprland.dispatch(request);
    }

    function workspaceByAddress(ws: string): HyprlandWorkspace {
        return ws ? workspaces.values.find(w => w.address === ws) ?? null : null;
    }

    function isSpecialWorkspace(ws: HyprlandWorkspace): bool {
        return ws?.lastIpcObject.type === "special";
    }

    function specialWorkspaceFor(mon: HyprlandMonitor): HyprlandWorkspace {
        return workspaceByAddress(mon?.lastIpcObject.specialWorkspace?.address ?? "");
    }

    // What Hyprland says of each window, by address: { text, ipc, workspace, monitor }. Bindings read this, never lastIpcObject
    // of a window: Quickshell announces title, workspace and lastIpcObject as one group, and when the first one makes a
    // binding let go of a later one, Qt calls what is already gone and the shell crashes
    property var windowFacts: ({})
    // The title, the window in use or the surface of one changed: what is not in windowFacts
    signal windowTouched()
    // Addresses of windows that are gone. An answer of Hyprland that was on its way while one closed brings it back
    // in Quickshell's list, and there it stays
    readonly property var closed: ({})
    property bool _factsQueued: false

    function ipc(toplevel: HyprlandToplevel): var {
        return windowFacts[toplevel?.address ?? ""]?.ipc ?? null;
    }

    // The fields a change of which counts
    function _ipcText(w: var): string {
        return JSON.stringify([w?.class, w?.initialClass, w?.title, w?.mapped, w?.floating, w?.pinned, w?.fullscreen, w?.focusHistoryID,
            w?.inhibitingIdle, w?.contentType, w?.pid, w?.workspace?.id, w?.workspace?.name, w?.at, w?.size, w?.tags]);
    }

    function _isAway(t: HyprlandToplevel): bool {
        return isMinimizedWorkspace(t.workspace) || (t.workspace !== null && !isSpecialWorkspace(t.workspace) && !t.workspace.active);
    }

    // Out of sight a program does not draw the size it is given: https://wayland.app/protocols/xdg-shell#xdg_toplevel:enum:state:entry:suspended
    function _drawnOf(t: HyprlandToplevel, old: var): var {
        const now = t.lastIpcObject;
        const size = JSON.stringify(now?.size ?? []);
        const away = _isAway(t);
        if (!old || old.drawn.size === "[]" || !away || now?.xwayland)
            return { size, away, whole: true };
        if (now?.workspace?.name !== t.workspace.name)
            return old.drawn;
        const resizedByLeaving = !now.floating && old.ipc?.workspace?.name !== now.workspace.name;
        const last = old.drawn.away || resizedByLeaving ? old.drawn.size : size;
        return { size: last, away, whole: last === size };
    }

    function scheduleWindowFacts(): void {
        if (_factsQueued)
            return;
        _factsQueued = true;
        Qt.callLater(root.takeWindowFacts);
    }

    function takeWindowFacts(): void {
        _factsQueued = false;
        const prev = windowFacts;
        const vals = toplevels.values.filter(t => !closed[t.address]);
        let changed = Object.keys(prev).length !== vals.length;
        const out = {};
        for (const t of vals) {
            const mon = t.monitor?.name ?? "";
            const old = prev[t.address];
            const text = _ipcText(t.lastIpcObject);
            const drawn = _drawnOf(t, old);
            if (old && old.workspace === t.workspace && old.monitor === mon && old.text === text && JSON.stringify(old.drawn) === JSON.stringify(drawn)) {
                out[t.address] = old;
            } else {
                changed = true;
                // A copy to the bottom: lastIpcObject itself stays tied to the window and changes later
                out[t.address] = { text, ipc: JSON.parse(JSON.stringify(t.lastIpcObject ?? null)), workspace: t.workspace, monitor: mon, drawn };
            }
        }
        if (changed)
            windowFacts = out;
    }

    Instantiator {
        model: Hyprland.toplevels
        delegate: Connections {
            required property HyprlandToplevel modelData

            target: modelData

            function onLastIpcObjectChanged(): void {
                root.scheduleWindowFacts();
            }
            function onWorkspaceChanged(): void {
                root.scheduleWindowFacts();
            }
            function onMonitorChanged(): void {
                root.scheduleWindowFacts();
            }
            function onTitleChanged(): void {
                root.windowTouched();
            }
            function onActivatedChanged(): void {
                root.windowTouched();
            }
            function onWaylandChanged(): void {
                root.windowTouched();
            }

            readonly property Connections surface: Connections {
                target: modelData.wayland

                function onActivatedChanged(): void {
                    root.windowTouched();
                }
            }
        }
        onObjectAdded: {
            root.scheduleWindowFacts();
            root.windowTouched();
        }
        onObjectRemoved: {
            root.scheduleWindowFacts();
            root.windowTouched();
        }
    }

    Instantiator {
        model: Hyprland.workspaces
        delegate: Connections {
            required property HyprlandWorkspace modelData

            target: modelData

            function onActiveChanged(): void {
                root.scheduleWindowFacts();
            }
        }
    }

    function hasFullscreenWindowOnWs(ws: HyprlandWorkspace): bool {
        return ws?.toplevels.values.some(t => ipc(t)?.fullscreen > 1) ?? false;
    }

    readonly property var coverBoard: new Uint32Array(64)

    function isCovered(mon: HyprlandMonitor): bool {
        if (!mon)
            return false;
        const seen = [mon.activeWorkspace, specialWorkspaceFor(mon)].reduce((all, ws) => all.concat(ws?.toplevels.values.map(t => ipc(t)) ?? []), []);
        for (let i = 0; i < seen.length; i++) {
            const w = seen[i];
            if (w && w.mapped !== false && w.fullscreen > 0)
                return true;
        }
        const scale = mon.scale > 0 ? mon.scale : 1;
        const rawW = Math.floor(mon.width / scale), rawH = Math.floor(mon.height / scale);
        const turned = (mon.lastIpcObject?.transform ?? 0) % 2 === 1;
        const monW = turned ? rawH : rawW, monH = turned ? rawW : rawH;
        const res = mon.lastIpcObject?.reserved ?? [0, 0, 0, 0];
        const x0 = mon.x + (res[0] ?? 0), y0 = mon.y + (res[1] ?? 0);
        const spanW = monW - (res[0] ?? 0) - (res[2] ?? 0);
        const spanH = monH - (res[1] ?? 0) - (res[3] ?? 0);
        if (spanW <= 0 || spanH <= 0)
            return false;
        const board = root.coverBoard;
        board.fill(0);
        for (let i = 0; i < seen.length; i++) {
            const w = seen[i];
            if (!w || w.mapped === false)
                continue;
            const wx = Number(w.at?.[0] ?? 0), wy = Number(w.at?.[1] ?? 0) - (w.floating ? 30 : 0);
            const ww = Math.max(0, Number(w.size?.[0] ?? 0));
            const wh = Math.max(0, Number(w.size?.[1] ?? 0)) + (w.floating ? 30 : 0);
            const left = Math.max(0, wx - x0), top = Math.max(0, wy - y0);
            const right = Math.min(spanW, wx + ww - x0), bottom = Math.min(spanH, wy + wh - y0);
            if (right <= left || bottom <= top)
                continue;
            const gx0 = (left * 64 / spanW) | 0;
            const gx1 = Math.min(64, ((right * 64 + spanW - 1) / spanW) | 0);
            const gy0 = (top * 32 / spanH) | 0;
            const gy1 = Math.min(32, ((bottom * 32 + spanH - 1) / spanH) | 0);
            if (gx1 <= gx0 || gy1 <= gy0)
                continue;
            const hi = gy1 >= 32 ? 0xFFFFFFFF : ((1 << gy1) - 1);
            const lo = gy0 <= 0 ? 0 : ((1 << gy0) - 1);
            const mask = (hi ^ lo) >>> 0;
            for (let gx = gx0; gx < gx1; gx++)
                board[gx] = (board[gx] | mask) >>> 0;
        }
        let tiles = 0;
        for (let gx = 0; gx < 64; gx++) {
            let v = board[gx];
            if (v === 0)
                continue;
            v = v - ((v >>> 1) & 0x55555555);
            v = (v & 0x33333333) + ((v >>> 2) & 0x33333333);
            tiles += (((v + (v >>> 4)) & 0x0F0F0F0F) * 0x01010101) >>> 24;
        }
        const threshold = focusedMonitor && focusedMonitor.name !== mon.name ? 1126 : 1638;
        return tiles > threshold;
    }

    function hasFullscreenWindow(mon: HyprlandMonitor): bool {
        const special = specialWorkspaceFor(mon);
        return special ? hasFullscreenWindowOnWs(special) : hasFullscreenWindowOnWs(mon?.activeWorkspace);
    }

    // Defensive escaping since Hyprland doesn't perform sanitization
    function luaString(value: string): string {
        return '"' + value.replace(/[\x00-\x1f\\"]/g, c => "\\" + c.charCodeAt(0).toString().padStart(3, "0")) + '"';
    }

    function windowAddress(addr: var): string {
        const clean = String(addr ?? "").replace(/^(?:address:)?(?:0x)?/i, "");
        return clean ? `address:0x${clean}` : "";
    }

    function isMinimizedWorkspace(ws: HyprlandWorkspace): bool {
        return ws?.name === "special:minimized";
    }

    function isMinimized(toplevel: HyprlandToplevel): bool {
        const known = windowFacts[toplevel?.address ?? ""];
        return (known?.workspace?.name ?? known?.ipc?.workspace?.name) === "special:minimized";
    }

    function minimizedToplevels(ignoredTags = []): list<HyprlandToplevel> {
        return toplevels.values.filter(t => isMinimized(t) && !isToplevelIgnored(t, ignoredTags));
    }

    function dispatchOn(mon: string, request: string): void {
        if (mon && focusedMonitor?.name !== mon)
            extras.message(`eval hl.dispatch(hl.dsp.focus({ monitor = ${luaString(mon)} }))\nhl.dispatch(${request})`);
        else
            dispatch(request);
    }

    function focusWorkspace(ws: var, mon = ""): void {
        dispatchOn(mon, `hl.dsp.focus({ workspace = ${luaString(String(ws))} })`);
    }

    // Desktops of a screen, in order, as { id, number, name }. The id is only for the functions
    // below; people see the number. Same rule as list() in hypr/hyprland/desktops.lua, which
    // keeps the names and says which ids belong to which screen.
    readonly property var desktops: JSON.parse(desktopsText)
    readonly property string desktopsText: {
        const st = desktopState;
        const block = st.block ?? 10000;
        const way = st.way ?? "separate";
        const offset = id => (id - 1) % block + 1;
        const base = mon => (st.screens?.[mon] ?? 0) * block;
        const own = (id, mon) => (st.owners?.[id] ?? "") !== "" ? st.owners[id] === mon : id - offset(id) === base(mon);
        const all = [];
        for (const w of workspaces.values) {
            const id = Number(w?.address);
            if (Number.isInteger(id) && id > 0)
                all.push({
                    id,
                    monitor: w.monitor?.name ?? ""
                });
        }
        const out = {};
        for (const mon of monitors.values) {
            const name = mon.name;
            let ids = way === "linked" ? all.map(w => base(name) + offset(w.id)) : all.filter(w => way === "shared" || w.monitor === name).map(w => w.id);
            const active = Number(mon.activeWorkspace?.address);
            if (active > 0)
                ids.push(active);
            ids = [...new Set(ids)].sort((a, b) => (way === "shared" ? 0 : own(b, name) - own(a, name)) || a - b);
            out[name] = ids.map((id, i) => ({
                        id,
                        number: i + 1,
                        name: st.names?.[way === "linked" ? offset(id) : id] ?? "",
                        screen: name
                    }));
        }
        return JSON.stringify(out);
    }
    property var desktopState: ({})

    // Hyprland does not tell when a window changes its place or size
    function refreshWindows(): void {
        Hyprland.refreshToplevels();
    }

    function desktopsOn(mon: string): var {
        return desktops[mon] ?? desktops[focusedMonitor?.name ?? ""] ?? [];
    }

    function desktopNumber(id: var): int {
        for (const list of Object.values(desktops)) {
            const found = list.find(d => d.id === Number(id));
            if (found)
                return found.number;
        }
        return 0;
    }

    // One of the functions of desktops.lua, with numbers and text as arguments
    function desktopCall(name, ...args) {
        const list = args.map(a => typeof a === "number" ? String(a) : a === null ? "nil" : luaString(String(a)));
        extras.message(`eval require("hyprland.desktops").${name}(${list.join(", ")})`);
    }

    function toggleSpecial(name: string, mon = ""): void {
        dispatchOn(mon, `hl.dsp.workspace.toggle_special(${luaString(trimWsName(name))})`);
    }

    // One of the functions of minimize.lua for one window
    function windowCall(name: string, addr: string): string {
        const selector = windowAddress(addr);
        return selector ? `require("hyprland.minimize").${name}(${luaString(selector)})` : "";
    }

    function evaluate(lua: string): void {
        if (lua)
            extras.message(`eval ${lua}`);
    }

    // Also from the minimized ones, and from those away for the desktop
    function focusWindow(addr: string): void {
        evaluate(windowCall("show", addr));
    }

    // The one in use is minimized, any other comes to the front
    function pressWindow(addr: string): void {
        evaluate(windowCall("press", addr));
    }

    function bringWindow(addr: string): void {
        const show = windowCall("show", addr);
        if (show)
            evaluate(`local still = hl.get_config("cursor.no_warps") hl.config({ cursor = { no_warps = true } }) pcall(function() ${show} end) hl.config({ cursor = { no_warps = still } })`);
    }

    function minimizeWindow(addr = ""): void {
        evaluate(windowCall("minimize", addr) || 'require("hyprland.minimize").minimize()');
    }

    function openWindow(win: HyprlandToplevel): void {
        if (isMinimized(win))
            restoreWindow(win.address);
        else
            focusWindow(win.address);
    }

    function restoreWindow(addr = ""): void {
        evaluate(windowCall("restore", addr) || 'require("hyprland.minimize").restore_last()');
    }

    function isUsedSpecial(ws: HyprlandWorkspace): bool {
        return isSpecialWorkspace(ws) && !isMinimizedWorkspace(ws) && ws.lastIpcObject.windows > 0;
    }

    function cycleSpecialWorkspace(direction: string): void {
        const used = workspaces.values.filter(isUsedSpecial);
        if (used.length === 0)
            return;

        const at = used.findIndex(w => w.address === focusedSpecialWorkspace?.address);
        const step = direction === "next" ? 1 : -1;
        const next = focusedSpecialWorkspace ? used[at < 0 ? 0 : (at + step + used.length) % used.length] : used.includes(lastSpecialWorkspace) ? lastSpecialWorkspace : used[0];
        focusWorkspace(next.name);
    }

    function monitorFor(screen: ShellScreen): HyprlandMonitor {
        return Hyprland.monitorFor(screen);
    }

    function trimWsName(name: string): string {
        return name.startsWith("special:") ? name.slice("special:".length) : name;
    }

    function toplevelsForWs(ws: string, ignoredTags = []): list<HyprlandToplevel> {
        return ws ? toplevels.values.filter(t => windowFacts[t.address]?.workspace?.address === ws && !isToplevelIgnored(t, ignoredTags)) : [];
    }

    function isToplevelIgnored(toplevel: HyprlandToplevel, ignoredTags = []): bool {
        if (closed[toplevel?.address])
            return true;
        const said = ipc(toplevel);
        if (!said?.class || !said.mapped)
            return true;

        return said.tags?.some(tag => ignoredTags.includes(tag.replace(/\*$/, ""))) ?? false;
    }

    function reloadDynamicConfs(): void {
        const keys = ["Caps_Lock", "Num_Lock", "code:66"];
        const flags = "{ locked = true, non_consuming = true, ignore_mods = true, release = true, transparent = true, submap_universal = true }";

        extras.batchMessage(keys.map(key => `eval hl.bind(${luaString(key)}, hl.dsp.global("caelestia:refreshDevices"), ${flags})`));
    }

    // A bar that changes its size while it is open: Hyprland tells its own scripts nothing of it
    readonly property string reserved: monitors.values.map(m => `${m.name} ${m.lastIpcObject?.reserved ?? ""}`).join()
    onReservedChanged: extras.message('eval local ok, d = pcall(require, "hyprland.displays") if ok then d.gather() end')

    onFocusedSpecialWorkspaceChanged: {
        if (focusedSpecialWorkspace && !isMinimizedWorkspace(focusedSpecialWorkspace))
            lastSpecialWorkspace = focusedSpecialWorkspace;
    }
    Component.onCompleted: {
        reloadDynamicConfs();
        _learnLeaveTime();
    }

    property bool _refreshQueued: false
    property var _wanted: new Set()
    property var _settle: new Set()
    property real _asked: 0

    function _refreshLists(lists: var): void {
        _asked = Date.now();
        if (lists.has("windows"))
            Hyprland.refreshToplevels();
        if (lists.has("workspaces"))
            Hyprland.refreshWorkspaces();
        if (lists.has("monitors"))
            Hyprland.refreshMonitors();
        lists.clear();
    }

    // Once for all events of a moment. The compositor answers between two pictures, so it is asked again only where
    // the first answer can be wrong: a window that still finds its place (moves), or a request so soon after another
    // that Quickshell may have dropped it (up to 300 ms when the shell is busy)
    function _queueRefresh(lists: var, moves = false): void {
        lists.forEach(list => _wanted.add(list));
        if (windowLeaving && !moves && !lists.includes("monitors"))
            return;
        if (moves || Date.now() - _asked < 300) {
            _wanted.forEach(list => _settle.add(list));
            settled.round = 0;
            settled.restart();
        }
        if (_refreshQueued)
            return;
        _refreshQueued = true;
        Qt.callLater(() => {
            _refreshQueued = false;
            root._refreshLists(root._wanted);
        });
    }

    function roomChanged(): void {
        _queueRefresh(["monitors"], true);
    }

    property bool windowLeaving: false

    function _windowLeaves(): void {
        windowLeaving = true;
        leaving.restart();
    }

    function _learnLeaveTime(): void {
        extras.batchRequest(["j/animations"], said => {
            const all = {};
            for (const a of said?.[0] ?? [])
                all[a.name] = a;
            const time = names => {
                const own = names.map(n => all[n]).find(a => a?.overridden);
                return own?.enabled ? own.speed * 100 : 0;
            };
            leaving.interval = Math.max(50, Math.min(3000, 50 + Math.max(time(["windowsOut", "windows", "global"]), time(["fadeOut", "fade", "global"]))));
        });
    }

    Timer {
        id: leaving

        interval: 250
        onTriggered: {
            root.windowLeaving = false;
            root._queueRefresh(["windows", "workspaces"]);
            root._learnLeaveTime();
        }
    }

    Timer {
        id: settled

        property int round: 0

        interval: round === 0 ? 500 : 1000
        onTriggered: {
            root._refreshLists(root._settle);
            round += 1;
            if (round < 10 && root.toplevels.values.some(t => !root.closed[t.address] && !t.lastIpcObject.class)) {
                root._settle.add("windows");
                restart();
            }
        }
    }

    // What an event makes old, and whether a window still moves after it; the first that fits
    readonly property var outdated: [
        [/^(workspace|moveworkspace|activespecial|focusedmon)$/, ["workspaces", "monitors"], false],
        [/^(openwindow|movewindow)$/, ["windows", "workspaces"], true],
        [/mon/, ["monitors"], false],
        [/workspace/, ["workspaces"], false],
        [/^(activewindow|urgent)$/, ["windows"], false],
        [/window|group|^(pin|fullscreen|changefloatingmode|minimized?)$/, ["windows"], true]
    ]

    // closewindow arrives after the lists have changed: https://github.com/quickshell-mirror/quickshell/blob/master/src/wayland/hyprland/ipc/connection.cpp
    Connections {
        function onObjectRemovedPre(): void {
            root._windowLeaves();
        }

        target: Hyprland.toplevels
    }

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            const n = event.name;
            if (n === "closewindow")
                root.closed[event.data] = true;
            else if (n === "openwindow")
                delete root.closed[event.data.split(",")[0]];
            if (n.endsWith("v2") || n === "windowtitle")
                return;

            if (n === "custom") {
                const [, topic, text] = /^muda-(?:shell>>)?(\w+)(?:>>([^]*))?$/.exec(event.data.trim()) ?? [];
                if (topic)
                    root.told(topic, text ?? "");
            } else if (n === "configreloaded") {
                extras.configReloaded();
                root.configReloaded();
                root.reloadDynamicConfs();
            } else if (n === "activelayout") {
                extras.refreshDevices();
            } else if (n === "openlayer" || n === "closelayer") {
                const ownPanel = /^(muda|caelestia)-/.test(event.data) && !/-bar-|exclusion/.test(event.data);
                if (!ownPanel)
                    root.roomChanged();
            } else if (n === "closewindow") {
                root._windowLeaves();
            } else {
                const [, lists, moves] = root.outdated.find(([names]) => names.test(n)) ?? [];
                if (lists)
                    root._queueRefresh(lists, moves);
            }
        }

        target: Hyprland
    }

    onTold: topic => {
        if (topic === "desktops") {
            desktopFile.reload();
        } else if (topic === "screens") {
            root._queueRefresh(["monitors"]);
            root.screensChanged();
        }
    }

    FileView {
        id: desktopFile

        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-desktops.json`
        printErrors: false
        onLoaded: {
            try {
                root.desktopState = JSON.parse(text());
            } catch (e) {}
        }
    }

    InternalIpc.Handler {
        function refreshDevices(): void {
            extras.refreshDevices();
        }

        function cycleSpecialWorkspace(direction: string): void {
            root.cycleSpecialWorkspace(direction);
        }

        function listSpecialWorkspaces(): string {
            return root.workspaces.values.filter(root.isUsedSpecial).map(w => w.name).join("\n");
        }

        target: "hypr"
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "refreshDevices"
        description: "Reload devices"
        onPressed: extras.refreshDevices()
        onReleased: extras.refreshDevices()
    }

    HyprExtras {
        id: extras
    }
}
