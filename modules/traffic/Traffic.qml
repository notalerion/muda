pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "kit"

Asking {
    id: root

    property bool awake: true
    property bool ready: false
    property bool paused: false
    property bool lineOpen: false

    property real now: Date.now() / 1000
    property var summary: ({
        totalApps: 0,
        activeApps: 0,
        totalConnections: 0,
        activeConnections: 0,
        telemetryCount: 0,
        backgroundCount: 0,
        unencryptedCount: 0,
        localCount: 0
    })

    readonly property int totalApps: root.summary.totalApps ?? 0
    readonly property int activeApps: root.summary.activeApps ?? 0
    readonly property int totalConnections: root.summary.totalConnections ?? 0
    readonly property int activeConnections: root.summary.activeConnections ?? 0
    readonly property int telemetryCount: root.summary.telemetryCount ?? 0
    readonly property int backgroundCount: root.summary.backgroundCount ?? 0
    readonly property int unencryptedCount: root.summary.unencryptedCount ?? 0
    readonly property int localCount: root.summary.localCount ?? 0

    property var apps: []
    property var connections: []
    property var appById: ({})
    property var connById: ({})
    property var frozenConns: ({})

    property string viewMode: "apps"
    property string filter: "all"
    property string query: ""
    property string sortBy: "attention"
    property bool descending: false
    property string selectedApp: ""
    property string selectedConn: ""

    readonly property bool appsShown: root.viewMode === "apps"
    readonly property string chosen: root.appsShown ? root.selectedApp : root.selectedConn
    readonly property var currentApp: root.appById[root.selectedApp] ?? null
    readonly property var currentConn: root.connById[root.selectedConn] ?? null
    readonly property var current: root.appsShown ? root.currentApp : root.currentConn
    readonly property bool narrowed: root.query !== "" || root.filter !== "all"
    readonly property int historyCount: root.connections.filter(c => !c.active).length

    readonly property var lastSorted: ({ way: "", place: new Map() })

    readonly property var figures: [
        { id: "totalApps", name: root.tr("Apps online"), filterId: "all", mode: "apps" },
        { id: "activeConnections", name: root.tr("Active"), filterId: "all", mode: "connections" },
        { id: "telemetryCount", name: root.tr("Telemetry"), filterId: "telemetry", mode: "" },
        { id: "backgroundCount", name: root.tr("In background"), filterId: "background", mode: "" },
        { id: "unencryptedCount", name: root.tr("Unencrypted"), filterId: "unencrypted", mode: "" }
    ]

    readonly property var filters: [
        { id: "all", name: root.tr("All"), count: root.appsShown ? root.apps.length : root.connections.length },
        { id: "telemetry", name: root.tr("Telemetry"), count: root.appsShown ? root.apps.filter(a => a.telemetryCount > 0).length : root.telemetryCount },
        { id: "background", name: root.tr("Background"), count: root.appsShown ? root.apps.filter(a => a.backgroundCount > 0).length : root.backgroundCount },
        { id: "unencrypted", name: root.tr("Unencrypted"), count: root.appsShown ? root.apps.filter(a => a.unencryptedCount > 0).length : root.unencryptedCount },
        { id: "local", name: root.tr("Local network"), count: root.appsShown ? root.apps.filter(a => a.localCount > 0).length : root.localCount }
    ]

    readonly property var orders: root.appsShown
        ? [["attention", root.tr("Attention")], ["connections", root.tr("Connections")], ["name", root.tr("Program")], ["recent", root.tr("Most recent")]]
        : [["attention", root.tr("Attention")], ["name", root.tr("Destination")], ["program", root.tr("Program")], ["recent", root.tr("Most recent")]]

    readonly property var shownApps: root.sortApps(
        Find.find(
            root.apps.filter(a => root.appFits(a)),
            root.query,
            a => `${a.name} ${a.appId} ${a.exe} ${a.headline} ${a.reason} ${(a.connections ?? []).map(cid => root.connById[cid]?.destination ?? "").join(" ")}`
        )
    )

    readonly property var shownConnections: root.sortConns(
        Find.find(
            root.connections.filter(c => root.connFits(c)),
            root.query,
            c => `${c.destination} ${c.remoteIp} ${c.remotePort} ${c.proto} ${c.appName} ${c.appId} ${c.networkType} ${c.reason}`
        )
    )

    readonly property var shown: root.appsShown ? root.shownApps : root.shownConnections

    readonly property string emptyText: {
        if (!root.ready)
            return root.tr("Inspecting active network connections...");
        if (root.query !== "")
            return root.tr("Nothing matches \"%1\".").arg(root.query);
        if (root.filter === "telemetry")
            return root.tr("No telemetry or analytics endpoints have been detected in this session.");
        if (root.filter === "unencrypted")
            return root.tr("All public internet connections seen so far use encryption.");
        if (root.filter === "background")
            return root.tr("No background process without an open window is talking to the internet.");
        if (root.filter === "local")
            return root.tr("No local network connections have been seen in this session.");
        return root.tr("No outbound network traffic right now.");
    }

    onAwakeChanged: {
        if (!root.awake) {
            root.frozenConns = ({});
            root.paused = false;
        }
    }

    function isFigure(id: string): bool {
        if (id === "telemetryCount")
            return root.filter === "telemetry";
        if (id === "backgroundCount")
            return root.filter === "background";
        if (id === "unencryptedCount")
            return root.filter === "unencrypted";
        if (id === "totalApps")
            return root.filter === "all" && root.appsShown;
        if (id === "activeConnections")
            return root.filter === "all" && !root.appsShown;
        return false;
    }

    function pickFigure(id: string): void {
        if (id === "totalApps") {
            root.viewMode = "apps";
            root.filter = "all";
            root.ensureSelection();
            return;
        }
        if (id === "activeConnections") {
            root.viewMode = "connections";
            root.filter = "all";
            root.ensureSelection();
            return;
        }
        const map = { telemetryCount: "telemetry", backgroundCount: "background", unencryptedCount: "unencrypted" };
        const next = map[id] ?? "all";
        root.filter = root.filter === next ? "all" : next;
        root.ensureSelection();
    }

    function setView(mode: string): void {
        if (mode !== "apps" && mode !== "connections")
            return;
        root.viewMode = mode;
        if (mode === "connections" && !root.selectedConn && root.currentApp?.connections?.length)
            root.selectedConn = root.currentApp.connections[0];
        else if (mode === "apps" && !root.selectedApp && root.currentConn)
            root.selectedApp = root.currentConn.appKey;
        root.ensureSelection();
    }

    function setFilter(next: string): void {
        root.filter = next;
        root.ensureSelection();
    }

    function showEverything(): void {
        root.query = "";
        root.filter = "all";
        root.ensureSelection();
    }

    function togglePause(): void {
        if (!root.paused) {
            const saved = {};
            for (const c of root.connections)
                saved[c.id] = Object.assign({}, c, { active: false, sockets: 0 });
            root.frozenConns = saved;
            root.paused = true;
        } else {
            root.paused = false;
        }
    }

    function clearHistory(): void {
        root.frozenConns = ({});
        if (source.running)
            source.write("clear\n");
        const activeOnly = root.connections.filter(c => c.active);
        root.rebuildFromConnections(activeOnly, root.now);
    }

    function choose(id: string): void {
        if (!id)
            return;
        if (id.startsWith("app:")) {
            root.selectedApp = id;
            const ap = root.appById[id];
            if (ap?.connections?.length && (!root.selectedConn || root.connById[root.selectedConn]?.appKey !== id))
                root.selectedConn = ap.connections[0];
        } else {
            root.selectedConn = id;
            const c = root.connById[id];
            if (c?.appKey)
                root.selectedApp = c.appKey;
        }
    }

    function inspectConnection(connId: string): void {
        if (!root.connById[connId])
            return;
        root.viewMode = "connections";
        if (!root.connFits(root.connById[connId]))
            root.filter = "all";
        root.choose(connId);
    }

    function inspectApp(appKey: string): void {
        if (!root.appById[appKey])
            return;
        root.viewMode = "apps";
        if (!root.appFits(root.appById[appKey]))
            root.filter = "all";
        root.choose(appKey);
    }

    function ensureSelection(): void {
        const list = root.shown;
        if (!list.length)
            return;
        if (!list.includes(root.chosen))
            root.choose(list[0]);
    }

    function move(step: int): void {
        const list = root.shown;
        if (!list.length)
            return;
        const cur = list.indexOf(root.chosen);
        const idx = cur < 0 ? 0 : Math.max(0, Math.min(list.length - 1, cur + step));
        root.choose(list[idx]);
    }

    function sort(column: string): void {
        if (root.sortBy === column)
            root.descending = !root.descending;
        else {
            root.sortBy = column;
            root.descending = false;
        }
    }

    function visitArg(what: string): void {
        const w = String(what ?? "").trim();
        if (!w)
            return;
        if (w === "apps" || w === "connections") {
            root.setView(w);
            return;
        }
        if (["all", "telemetry", "background", "unencrypted", "local"].includes(w)) {
            root.setFilter(w);
            return;
        }
        root.query = w;
    }

    function appFits(a: var): bool {
        if (root.filter === "telemetry")
            return a.telemetryCount > 0;
        if (root.filter === "background")
            return a.backgroundCount > 0;
        if (root.filter === "unencrypted")
            return a.unencryptedCount > 0;
        if (root.filter === "local")
            return a.localCount > 0;
        return true;
    }

    function connFits(c: var): bool {
        if (root.filter === "telemetry")
            return Boolean(c.isTelemetry);
        if (root.filter === "background")
            return Boolean(c.isBackground);
        if (root.filter === "unencrypted")
            return Boolean(c.isUnencrypted);
        if (root.filter === "local")
            return Boolean(c.isLocal);
        return true;
    }

    function rankOf(cat: string): int {
        return ({ telemetry: 0, unencrypted: 1, background: 2, normal: 3, local: 4 })[cat] ?? 4;
    }

    function sortApps(list: var): var {
        const turn = root.descending ? -1 : 1;
        const by = {
            attention: (a, b) => root.rankOf(a.category) - root.rankOf(b.category) || Number(b.active) - Number(a.active) || b.telemetryCount - a.telemetryCount || b.activeConnections - a.activeConnections,
            connections: (a, b) => b.activeConnections - a.activeConnections || b.totalConnections - a.totalConnections,
            name: (a, b) => a.name.localeCompare(b.name),
            recent: (a, b) => b.lastSeen - a.lastSeen
        };
        const cmp = by[root.sortBy] ?? by.attention;
        const way = `apps:${root.sortBy}:${turn}`;
        const place = root.lineOpen && root.lastSorted.way === way ? root.lastSorted.place : new Map();
        const stays = (a, b) => place.has(a.id) && place.has(b.id) ? place.get(a.id) - place.get(b.id) : Number(place.has(b.id)) - Number(place.has(a.id));
        const ids = list.slice().sort((a, b) => stays(a, b) || turn * (cmp(a, b) || a.name.localeCompare(b.name)) || (a.id < b.id ? -1 : 1)).map(a => a.id);
        root.lastSorted.way = way;
        root.lastSorted.place = new Map(ids.map((id, i) => [id, i]));
        return ids;
    }

    function sortConns(list: var): var {
        const turn = root.descending ? -1 : 1;
        const by = {
            attention: (a, b) => root.rankOf(a.category) - root.rankOf(b.category) || Number(b.active) - Number(a.active) || b.lastSeen - a.lastSeen,
            name: (a, b) => a.destination.localeCompare(b.destination),
            program: (a, b) => a.appName.localeCompare(b.appName) || a.destination.localeCompare(b.destination),
            recent: (a, b) => b.lastSeen - a.lastSeen
        };
        const cmp = by[root.sortBy] ?? by.attention;
        const way = `conns:${root.sortBy}:${turn}`;
        const place = root.lineOpen && root.lastSorted.way === way ? root.lastSorted.place : new Map();
        const stays = (a, b) => place.has(a.id) && place.has(b.id) ? place.get(a.id) - place.get(b.id) : Number(place.has(b.id)) - Number(place.has(a.id));
        const ids = list.slice().sort((a, b) => stays(a, b) || turn * (cmp(a, b) || a.destination.localeCompare(b.destination)) || (a.id < b.id ? -1 : 1)).map(c => c.id);
        root.lastSorted.way = way;
        root.lastSorted.place = new Map(ids.map((id, i) => [id, i]));
        return ids;
    }

    function itemOf(id: string): var {
        return root.appById[id] ?? root.connById[id] ?? null;
    }

    function pictureOf(item: var): string {
        const appId = item?.appId ?? "";
        return Pictures.program(appId, appId) || Pictures.icon("preferences-system-network") || Pictures.generic;
    }

    function categoryLabel(cat: string): string {
        return ({
            telemetry: root.tr("Telemetry"),
            unencrypted: root.tr("Unencrypted"),
            background: root.tr("Background"),
            local: root.tr("Local network"),
            normal: root.tr("Standard")
        })[cat] ?? root.tr("Standard");
    }

    function isAlertCategory(cat: string): bool {
        return cat === "telemetry" || cat === "unencrypted";
    }

    function isWarnCategory(cat: string): bool {
        return cat === "background";
    }

    function agoText(epoch: real): string {
        if (!epoch || epoch <= 0)
            return "";
        const sec = Math.max(0, Math.round(root.now - epoch));
        if (sec < 5)
            return root.tr("just now");
        if (sec < 60)
            return root.tr("%1s ago").arg(sec);
        if (sec < 3600)
            return root.tr("%1m ago").arg(Math.floor(sec / 60));
        return root.tr("%1h ago").arg(Math.floor(sec / 3600));
    }

    function statusText(item: var): string {
        if (!item)
            return "";
        if (item.active)
            return root.tr("Active now");
        return root.tr("Seen %1").arg(root.agoText(item.lastSeen));
    }

    function windowText(item: var): string {
        if (!item)
            return "";
        return item.hasWindow ? root.tr("Open window on desktop") : root.tr("Running silently in background (no open window)");
    }

    function encryptionText(conn: var): string {
        if (!conn)
            return "";
        if (conn.encrypted)
            return root.tr("Encrypted (%1)").arg(conn.proto);
        if (conn.isLocal)
            return root.tr("Local network (%1)").arg(conn.proto);
        if (conn.proto === "DNS")
            return root.tr("Plain DNS query (domain name visible to network)");
        return root.tr("Unencrypted plain text (%1)").arg(conn.proto);
    }

    function nameOf(id: string): string {
        const a = root.appById[id], c = root.connById[id];
        if (a)
            return `${a.name}, ${a.headline}`;
        if (c)
            return `${c.appName} -> ${c.destination}, ${root.categoryLabel(c.category)}`;
        return "";
    }

    function connectionsOfApp(appId: string): var {
        const a = root.appById[appId];
        if (!a)
            return [];
        return (a.connections ?? []).map(cid => root.connById[cid]).filter(c => Boolean(c));
    }

    function factsOf(id: string): var {
        const a = root.appById[id];
        if (a) {
            return [
                [root.tr("Status"), root.statusText(a)],
                [root.tr("Visibility"), root.windowText(a)],
                [root.tr("Classification"), root.categoryLabel(a.category)],
                [root.tr("Active connections"), String(a.activeConnections)],
                [root.tr("Destinations seen"), String(a.totalConnections)],
                [root.tr("Telemetry flagged"), a.telemetryCount > 0 ? String(a.telemetryCount) : root.tr("None")],
                [root.tr("Unencrypted"), a.unencryptedCount > 0 ? String(a.unencryptedCount) : root.tr("None")],
                [root.tr("PID"), a.pid > 0 ? String(a.pid) : ""],
                [root.tr("Account"), a.user === "root" ? root.tr("System (root)") : a.user],
                [root.tr("Binary path"), a.exe]
            ].filter(pair => Boolean(pair[1]));
        }
        const c = root.connById[id];
        if (c) {
            return [
                [root.tr("Program"), c.appName],
                [root.tr("Status"), c.active ? `${root.tr("Active now")} (${c.state})` : `${root.tr("Ended")} · ${root.agoText(c.lastSeen)}`],
                [root.tr("Domain"), c.host || root.tr("Direct IP address (no reverse DNS)")],
                [root.tr("IP & port"), c.remoteIp.includes(":") ? `[${c.remoteIp}]:${c.remotePort}` : `${c.remoteIp}:${c.remotePort}`],
                [root.tr("Protocol"), c.proto === c.transport ? c.proto : `${c.proto} (${c.transport})`],
                [root.tr("Network / region"), c.networkType],
                [root.tr("Encryption"), root.encryptionText(c)],
                [root.tr("Visibility"), root.windowText(c)],
                [root.tr("Why flagged"), c.reason],
                [root.tr("Session hits"), c.hits === 1 ? root.tr("Seen once") : root.tr("Seen %1 times").arg(c.hits)],
                [root.tr("PID"), c.pid > 0 ? String(c.pid) : ""],
                [root.tr("Process"), c.comm && c.comm !== c.appId ? c.comm : ""],
                [root.tr("Binary path"), c.exe]
            ].filter(pair => Boolean(pair[1]));
        }
        return [];
    }

    function copyDetails(id: string): void {
        const item = root.itemOf(id);
        if (!item)
            return;
        const lines = [];
        if (id.startsWith("app:")) {
            lines.push(`${item.name} (${item.appId})`);
            lines.push(item.explanation);
            for (const [k, v] of root.factsOf(id))
                lines.push(`${k}: ${v}`);
            const conns = root.connectionsOfApp(id);
            if (conns.length) {
                lines.push("");
                lines.push(root.tr("Destinations:"));
                for (const c of conns)
                    lines.push(`- ${c.destination} (${c.remoteIp}:${c.remotePort}, ${c.proto}) [${root.categoryLabel(c.category)}: ${c.reason}]`);
            }
        } else {
            lines.push(`${item.appName} -> ${item.destination}`);
            lines.push(item.explanation);
            for (const [k, v] of root.factsOf(id))
                lines.push(`${k}: ${v}`);
        }
        root.copy(lines.join("\n"));
    }

    function copyDestination(id: string): void {
        const c = root.connById[id];
        if (c) {
            root.copy(c.host || (c.remoteIp.includes(":") ? `[${c.remoteIp}]:${c.remotePort}` : `${c.remoteIp}:${c.remotePort}`));
            return;
        }
        const a = root.appById[id];
        if (a) {
            const conns = root.connectionsOfApp(id);
            root.copy(conns.map(x => x.destination).join("\n") || a.name);
        }
    }

    function copyPath(id: string): void {
        const item = root.itemOf(id);
        if (item?.exe)
            root.copy(item.exe);
    }

    Process {
        id: source

        running: root.awake && !root.paused
        command: [
            "sh",
            "-c",
            "if [ ! -x \"$1\" ] && [ -f \"$2\" ]; then bash \"$2\" >/dev/null 2>&1 || true; fi; BLOOD_THREADS=1 exec \"$1\" watch",
            "sh",
            Quickshell.shellPath("../../build/plugins/muda-traffic"),
            Quickshell.shellPath("../../plugins/muda-traffic/build.sh")
        ]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (!root.paused && line.trim() !== "")
                    root.take(JSON.parse(line));
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    root.error = line.trim();
            }
        }
        onExited: code => {
            if (code && root.awake && !root.paused) {
                root.ready = true;
                root.error = root.error || root.tr("The network traffic analyzer stopped unexpectedly.");
            }
        }
    }

    function take(message: var): void {
        const nowSec = message.now || (Date.now() / 1000);
        const mergedMap = Object.assign({}, root.frozenConns);
        for (const c of (message.connections ?? [])) {
            const prior = mergedMap[c.id];
            if (prior) {
                mergedMap[c.id] = Object.assign({}, c, {
                    firstSeen: Math.min(prior.firstSeen || c.firstSeen, c.firstSeen),
                    hits: Math.max(prior.hits || 1, c.hits)
                });
            } else {
                mergedMap[c.id] = c;
            }
        }
        if (Object.keys(root.frozenConns).length > 0) {
            root.frozenConns = mergedMap;
            root.rebuildFromConnections(Object.values(mergedMap), nowSec);
            return;
        }
        const appsMap = {}, connsMap = {};
        for (const c of (message.connections ?? []))
            connsMap[c.id] = c;
        for (const a of (message.apps ?? []))
            appsMap[a.id] = a;
        root.now = nowSec;
        root.connById = connsMap;
        root.appById = appsMap;
        root.connections = message.connections ?? [];
        root.apps = message.apps ?? [];
        root.summary = message.summary ?? root.summary;
        root.ready = true;
        root.ensureSelection();
    }

    function rebuildFromConnections(connList: var, nowSec: real): void {
        const connsMap = {}, appsGroup = {};
        let activeConns = 0, tel = 0, bg = 0, unenc = 0, loc = 0;
        for (const c of connList) {
            connsMap[c.id] = c;
            if (c.active)
                activeConns++;
            if (c.isTelemetry)
                tel++;
            if (c.isBackground)
                bg++;
            if (c.isUnencrypted)
                unenc++;
            if (c.isLocal)
                loc++;
            let ap = appsGroup[c.appKey];
            if (!ap) {
                ap = {
                    id: c.appKey,
                    appId: c.appId,
                    name: c.appName,
                    pid: c.pid,
                    comm: c.comm,
                    exe: c.exe,
                    user: c.user,
                    hasWindow: c.hasWindow,
                    active: c.active,
                    activeConnections: 0,
                    totalConnections: 0,
                    telemetryCount: 0,
                    unencryptedCount: 0,
                    backgroundCount: 0,
                    localCount: 0,
                    category: c.category,
                    reason: c.reason,
                    headline: "",
                    explanation: "",
                    firstSeen: c.firstSeen,
                    lastSeen: c.lastSeen,
                    connections: []
                };
                appsGroup[c.appKey] = ap;
            }
            ap.hasWindow = ap.hasWindow || c.hasWindow;
            ap.active = ap.active || c.active;
            if (c.active)
                ap.activeConnections++;
            ap.totalConnections++;
            if (c.isTelemetry)
                ap.telemetryCount++;
            if (c.isUnencrypted)
                ap.unencryptedCount++;
            if (c.isBackground)
                ap.backgroundCount++;
            if (c.isLocal)
                ap.localCount++;
            if (root.rankOf(c.category) < root.rankOf(ap.category)) {
                ap.category = c.category;
                ap.reason = c.reason;
            }
            ap.firstSeen = Math.min(ap.firstSeen, c.firstSeen);
            ap.lastSeen = Math.max(ap.lastSeen, c.lastSeen);
            ap.connections.push(c.id);
        }
        const appsList = Object.values(appsGroup);
        let activeAppsCount = 0;
        for (const ap of appsList) {
            if (ap.active)
                activeAppsCount++;
            const parts = [];
            if (ap.telemetryCount > 0)
                parts.push(ap.telemetryCount === 1 ? root.tr("1 telemetry endpoint") : root.tr("%1 telemetry endpoints").arg(ap.telemetryCount));
            if (ap.unencryptedCount > 0)
                parts.push(ap.unencryptedCount === 1 ? root.tr("1 unencrypted") : root.tr("%1 unencrypted").arg(ap.unencryptedCount));
            if (!ap.hasWindow && ap.backgroundCount > 0)
                parts.push(root.tr("Silent in background"));
            parts.push(ap.activeConnections > 0
                ? (ap.activeConnections === 1 ? root.tr("1 active connection") : root.tr("%1 active connections").arg(ap.activeConnections))
                : (ap.totalConnections === 1 ? root.tr("1 recent connection") : root.tr("%1 recent connections").arg(ap.totalConnections)));
            ap.headline = parts.join(" · ");
            ap.explanation = `${ap.name} (${ap.headline}).`;
        }
        root.now = nowSec;
        root.connById = connsMap;
        root.appById = appsGroup;
        root.connections = connList;
        root.apps = appsList;
        root.summary = {
            totalApps: appsList.length,
            activeApps: activeAppsCount,
            totalConnections: connList.length,
            activeConnections: activeConns,
            telemetryCount: tel,
            backgroundCount: bg,
            unencryptedCount: unenc,
            localCount: loc
        };
        root.ready = true;
        root.ensureSelection();
    }
}
