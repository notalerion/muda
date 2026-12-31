// SPDX-License-Identifier: GPL-3.0-or-later
// Everything the window knows and does, for all styles: what services.py found, how it is searched,
// sorted and written, and what the buttons do. Draws nothing. What a face may use: README.md
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "kit"

Scope {
    id: root

    // --- What there is ---
    property bool awake: true               // false: nothing is read
    property bool ready: false              // the first answer came
    property var summary: ({ running: 0, failed: 0, ports: 0, outside: 0 })
    property var services: []
    property var ports: []
    property var serviceById: ({})
    property var portById: ({})

    // --- What is shown ---
    property string page: "services"        // services | ports
    property string query: ""
    property string kind: ""                // "" all, or one of kinds
    property string show: "all"             // all | running | failed | stopped
    property string reach: ""               // ports: "" all | computer | outside
    property string sortBy: "state"         // state | name | cpu | memory | since | boot
    property string portSort: "port"        // port | name | program | reach
    property bool descending: false
    property string selected: ""            // id of a service
    property string selectedPort: ""
    readonly property var current: root.serviceById[root.selected] ?? null
    readonly property var currentPort: root.portById[root.selectedPort] ?? null
    readonly property var troubled: root.services.filter(s => root.inTrouble(s))

    // Lists of ids: give them to a ScriptModel, so that rows stay the same ones while their figures change
    readonly property var shown: root.sorted(Find.find(root.services.filter(s => root.fits(s)), root.query, s => `${s.name} ${s.about} ${s.unit} ${s.program} ${s.ports.map(p => root.portById[p]?.port ?? "").join(" ")}`))
    readonly property var shownPorts: root.sortedPorts(Find.find(root.ports.filter(p => root.reach === "" || (p.reach === "computer") === (root.reach === "computer")), root.query, p => `${p.port} ${p.protocol} ${p.address} ${p.name} ${p.program} ${root.serviceById[p.service]?.name ?? ""}`))

    readonly property bool portsShown: root.page === "ports"
    readonly property string chosen: root.portsShown ? root.selectedPort : root.selected
    readonly property bool narrowed: root.query !== "" || root.kind !== "" || root.show !== "all" || root.reach !== ""

    // Heads only when there is more than one group: [{ title, ids }]
    readonly property var groups: {
        if (root.portsShown)
            return [{ title: "", ids: root.shownPorts }];
        const all = root.shown.map(id => root.serviceById[id]).filter(s => s);
        const of = fits => all.filter(fits).map(s => s.id);
        const parts = [
            { title: root.tr("Needs attention"), ids: of(s => root.inTrouble(s)) },
            { title: root.tr("Favorites"), ids: of(s => s.pinned && !root.inTrouble(s)) },
            { title: root.tr("Everything else"), ids: of(s => !s.pinned && !root.inTrouble(s)) }
        ].filter(g => g.ids.length > 0);
        return parts.length === 1 && parts[0].title === root.tr("Everything else") ? [{ title: "", ids: parts[0].ids }] : parts;
    }

    // The four numbers at the top
    readonly property var figures: [
        { id: "running", name: root.tr("Running") }, { id: "failed", name: root.tr("Failed") },
        { id: "ports", name: root.tr("Open ports") }, { id: "outside", name: root.tr("From outside") }
    ]

    function isFigure(id: string): bool {
        return id === "ports" ? root.portsShown && root.reach === "" : id === "outside" ? root.portsShown && root.reach === "outside" : !root.portsShown && root.show === id;
    }

    // The same one again shows all of them
    function pickFigure(id: string): void {
        const again = root.isFigure(id), ports = id === "ports" || id === "outside";
        root.visit(ports ? "ports" : "services", "");
        if (again)
            return;
        if (ports)
            root.reach = id === "outside" ? "outside" : "";
        else
            root.show = id;
    }

    function visit(page: string, kind: string): void {
        root.closeLog();
        root.page = page;
        root.kind = kind;
        root.show = "all";
        root.reach = "";
    }

    function showEverything(): void {
        root.query = "";
        root.visit(root.page, "");
    }

    function choose(id: string): void {
        if (root.portsShown)
            root.selectedPort = id;
        else
            root.selected = id;
    }

    readonly property string emptyText: {
        if (!root.ready)
            return root.tr("Reading the services...");
        if (root.query)
            return root.tr("Nothing here is called \"%1\".").arg(root.query);
        if (root.portsShown)
            return root.reach === "outside" ? root.tr("No port can be reached from outside.") : root.tr("No program listens on a port.");
        return root.show === "failed" ? root.tr("Everything is fine. No service has failed.") : root.tr("There are no services to show.");
    }

    readonly property var orders: root.portsShown ? [["port", root.tr("Number")], ["name", root.tr("Name")], ["program", root.tr("Program")], ["reach", root.tr("Who can reach it")]]
        : [["state", root.tr("Status")], ["name", root.tr("Name")], ["cpu", root.tr("CPU")], ["memory", root.tr("Memory")], ["since", root.tr("Newest")], ["boot", root.tr("Start")]]
    readonly property string order: root.portsShown ? root.portSort : root.sortBy

    // --- What is going on ---
    property var busy: ({})                 // id -> what is being done with it
    property string error: ""               // the last thing that went wrong, in words
    property var asking: null               // { title, body, accept }: answer(true or false)

    property string logId: ""               // the service whose log is open
    property var logLines: []               // { time, level, text }
    property string logQuery: ""
    property string logError: ""
    property bool logLoading: false
    readonly property var shownLog: Find.find(root.logLines, root.logQuery, l => l.text)
    readonly property string logEmpty: {
        if (root.logError || root.logLoading)
            return root.logError || root.tr("Reading the log...");
        return root.logQuery ? root.tr("No line has \"%1\" in it.").arg(root.logQuery) : root.tr("This service has not written anything yet.");
    }

    signal copied(what: string)

    // All words pass here, so tools/words finds them
    function tr(text: string): string {
        return text;
    }

    // --- Words ---

    readonly property var kindNames: ({
            network: root.tr("Network"), media: root.tr("Sound and media"), development: root.tr("Development"), databases: root.tr("Databases"),
            desktop: root.tr("Desktop"), system: root.tr("System"), other: root.tr("Other")
        })
    // [{ id, name, count }], only those that have something
    readonly property var kinds: Object.keys(root.kindNames).map(k => ({ id: k, name: root.kindNames[k], count: root.services.filter(s => s.kind === k).length })).filter(k => k.count > 0)

    function stateText(s: var): string {
        const doing = root.busy[s.id];
        if (doing) {
            const words = { start: root.tr("Starting"), stop: root.tr("Stopping"), restart: root.tr("Restarting") };
            if (words[doing])
                return words[doing];
        }
        return ({ running: root.tr("Running"), failed: root.tr("Failed"), looping: root.tr("Keeps restarting"), stopped: root.tr("Stopped"), starting: root.tr("Starting") })[s.state] ?? "";
    }

    function nameOf(id: string): string {
        const s = root.serviceById[id], p = root.portById[id];
        return s ? `${s.name}, ${root.stateText(s)}` : p ? `${p.port} ${p.name}, ${root.reachText(p)}` : "";
    }

    function troubleText(s: var): string {
        return s?.state === "looping" ? root.tr("It starts and ends again and again. The log says why.") : s?.state === "failed" ? root.tr("It ended with an error. The log says why.") : "";
    }

    // [[name, value]] of a service or a port, in the order of `which`; what is not known is left out
    function facts(id: string, which: var): var {
        const s = root.serviceById[id], p = root.portById[id];
        const known = s ? root.serviceFacts(s) : p ? root.portFacts(p) : {};
        return which.map(w => known[w] ?? ["", ""]).filter(f => f[1]);
    }

    function serviceFacts(s: var): var {
        const runs = root.runs(s), timed = s.since > 0 && (s.state === "failed" || runs && s.state !== "looping");
        return {
            state: [root.tr("Status"), root.stateText(s)],
            since: [runs ? root.tr("Running for") : root.tr("Failed"), !timed ? "" : runs ? root.since(s.since) : root.tr("%1 ago").arg(root.since(s.since))],
            restarts: [root.tr("Restarts"), s.restarts ? String(s.restarts) : ""],
            cpu: [root.tr("CPU"), runs ? root.percent(s.cpu) : ""],
            memory: [root.tr("Memory"), root.size(s.memory) || (runs ? "0 KB" : "")],
            program: [root.tr("Program"), s.program],
            pid: [root.tr("PID"), s.pid ? String(s.pid) : ""],
            boot: [root.tr("Starts"), root.bootText(s)],
            scope: [root.tr("Belongs to"), s.scope === "user" ? root.tr("You") : root.tr("System")],
            kind: [root.tr("Group"), root.kindNames[s.kind] ?? ""],
            vital: [root.tr("If it stops"), s.vital],
            unit: [root.tr("Unit"), s.unit]
        };
    }

    function portFacts(p: var): var {
        return {
            port: [root.tr("Port"), `${p.port} ${p.protocol.toUpperCase()}`],
            reach: [root.tr("Reachable by"), root.reachText(p)],
            address: [root.tr("Address"), root.addressText(p)],
            program: [root.tr("Program"), p.program],
            pid: [root.tr("PID"), p.pid ? String(p.pid) : ""],
            service: [root.tr("Service"), root.serviceById[p.service]?.name ?? ""]
        };
    }

    function bootText(s: var): string {
        if (s.boot === "fixed")
            return root.tr("When it is needed");
        if (s.boot === "off")
            return root.tr("Only by hand");
        return s.scope === "user" ? root.tr("When you sign in") : root.tr("When the computer starts");
    }

    function scopeText(s: var): string {
        return s.scope === "user" ? root.tr("Yours") : root.tr("System");
    }

    function reachText(p: var): string {
        return ({ computer: root.tr("Only this computer"), network: root.tr("Local network"), everybody: root.tr("Everybody") })[p.reach] ?? "";
    }

    function reachAbout(p: var): string {
        return ({ computer: root.tr("Only programs on this computer can reach it."), network: root.tr("Devices in one of your own networks can reach it."),
                everybody: root.tr("Any device that finds this computer can reach it, unless a firewall stops it.") })[p.reach] ?? "";
    }

    function percent(value: real): string {
        return value < 0.05 ? "0%" : value < 10 ? `${value.toFixed(1)}%` : `${Math.round(value)}%`;
    }

    function size(bytes: real): string {
        for (const [unit, step] of [["GB", 1073741824], ["MB", 1048576]]) {
            if (bytes >= step)
                return `${(bytes / step).toFixed(unit === "GB" ? 1 : 0)} ${unit}`;
        }
        return bytes > 0 ? `${Math.ceil(bytes / 1024)} KB` : "";
    }

    property real now: Date.now() / 1000

    function since(epoch: real): string {
        const seconds = Math.max(0, root.now - epoch);
        if (epoch <= 0)
            return "";
        if (seconds < 60)
            return root.tr("less than a minute");
        const [n, one, many] = seconds < 3600 ? [seconds / 60, root.tr("1 minute"), root.tr("%1 minutes")] : seconds < 86400 ? [seconds / 3600, root.tr("1 hour"), root.tr("%1 hours")] : [seconds / 86400, root.tr("1 day"), root.tr("%1 days")];
        return Math.floor(n) === 1 ? one : many.arg(Math.floor(n));
    }

    function addressText(p: var): string {
        if (p.address === "0.0.0.0" || p.address === "::")
            return root.tr("All addresses");
        return p.address;
    }

    // --- Search and order ---

    function runs(s: var): bool {
        return s.state !== "stopped" && s.state !== "failed";
    }

    function inTrouble(s: var): bool {
        return s.state === "failed" || s.state === "looping";
    }

    function fits(s: var): bool {
        if (root.kind !== "" && s.kind !== root.kind)
            return false;
        return root.show === "running" ? ["running", "starting"].includes(s.state) : root.show === "failed" ? root.inTrouble(s) : root.show !== "stopped" || s.state === "stopped";
    }

    // Trouble first, then favourites, whatever the order is
    function sorted(list: var): var {
        const states = ["failed", "looping", "starting", "running", "stopped"];
        const first = s => root.inTrouble(s) ? 0 : s.pinned ? 1 : 2;
        const by = {
            state: (a, b) => states.indexOf(a.state) - states.indexOf(b.state),
            name: (a, b) => 0,
            cpu: (a, b) => b.cpu - a.cpu,
            memory: (a, b) => b.memory - a.memory,
            since: (a, b) => b.since - a.since,
            boot: (a, b) => ["on", "off", "fixed"].indexOf(a.boot) - ["on", "off", "fixed"].indexOf(b.boot)
        };
        const order = by[root.sortBy] ?? by.state, turn = root.descending ? -1 : 1;
        return list.sort((a, b) => first(a) - first(b) || turn * (order(a, b) || a.name.localeCompare(b.name)) || (a.id < b.id ? -1 : 1)).map(s => s.id);
    }

    function sortedPorts(list: var): var {
        const reaches = ["everybody", "network", "computer"];
        const by = {
            port: (a, b) => a.port - b.port,
            name: (a, b) => a.name.localeCompare(b.name),
            program: (a, b) => a.program.localeCompare(b.program),
            reach: (a, b) => reaches.indexOf(a.reach) - reaches.indexOf(b.reach)
        };
        const order = by[root.portSort] ?? by.port, turn = root.descending ? -1 : 1;
        return list.sort((a, b) => turn * (order(a, b) || a.port - b.port) || (a.id < b.id ? -1 : 1)).map(p => p.id);
    }

    // The same column again turns the order around
    function sort(column: string): void {
        const name = root.portsShown ? "portSort" : "sortBy";
        root.descending = root[name] === column && !root.descending;
        root[name] = column;
    }

    // Keyboard: one row up or down
    function move(step: int): void {
        const list = root.portsShown ? root.shownPorts : root.shown;
        if (list.length)
            root.choose(list[Math.max(0, Math.min(list.length - 1, list.indexOf(root.chosen) + step))]);
    }

    // --- Actions ---

    readonly property var deedNames: ({
            start: root.tr("Start"), stop: root.tr("Stop"), restart: root.tr("Restart"), log: root.tr("Log"), clear: root.tr("Dismiss"), boot: root.tr("Start by itself"),
            pin: root.tr("Favorite"), folder: root.tr("Open folder"), name: root.tr("Copy service name"),
            web: root.tr("Open in browser"), address: root.tr("Copy address"), service: root.tr("Go to service"), end: root.tr("End program")
        })

    // What one can do with a service or a port. text: on a button; says: the whole sentence; fits: it makes sense now;
    // off: it cannot be pressed; on: for those that are switched
    function deed(id: string, what: string): var {
        const s = root.serviceById[id], p = root.portById[id];
        const one = (s ? root.serviceDeeds(s) : p ? root.portDeeds(p) : {})[what];
        const text = root.deedNames[what], fits = Boolean(one) && (one.fits ?? true);
        return { text, says: one?.says ?? text, fits, off: !fits || Boolean(one.waits && root.busy[id]), on: one?.on ?? false, run: one?.run ?? (() => {}) };
    }

    // The ones for a row of buttons
    function buttons(id: string): var {
        const all = root.serviceById[id] ? ["start", "stop", "restart", "log", "clear", "boot", "pin", "folder"] : ["web", "address", "service", "end"];
        return all.filter(what => root.deed(id, what).fits);
    }

    function serviceDeeds(s: var): var {
        const runs = root.runs(s), byItself = s.boot === "on";
        return {
            start: { fits: !runs, waits: true, run: () => root.act(s.id, "start") },
            stop: { fits: runs, waits: true, run: () => root.act(s.id, "stop") },
            restart: { fits: runs, waits: true, run: () => root.act(s.id, "restart") },
            log: { says: root.tr("Open log"), run: () => root.openLog(s.id) },
            clear: { says: root.tr("Clear the failure"), fits: s.state === "failed", waits: true, run: () => root.act(s.id, "clear") },
            boot: { says: byItself ? root.tr("Do not start by itself") : root.tr("Start by itself"), fits: s.boot !== "fixed", waits: true, on: byItself, run: () => root.act(s.id, byItself ? "disable" : "enable") },
            pin: { says: s.pinned ? root.tr("Remove from favorites") : root.tr("Add to favorites"), on: s.pinned, run: () => root.pin(s.id, !s.pinned) },
            folder: { says: root.tr("Open file location"), fits: s.file !== "", run: () => root.openFolder(s.id) },
            name: { run: () => root.copy(s.unit) }
        };
    }

    function portDeeds(p: var): var {
        return {
            web: { fits: p.web, run: () => root.openWeb(p.id) },
            address: { run: () => root.copyAddress(p.id) },
            service: { fits: Boolean(root.serviceById[p.service]), run: () => root.goToService(p.service) },
            end: { fits: p.mine, waits: true, run: () => root.end(p.id) }
        };
    }

    // what: start | stop | restart | enable | disable | clear (forgets a failure)
    function act(id: string, what: string): void {
        const s = root.serviceById[id];
        if (!s || root.busy[id])
            return;
        if (s.vital && (what === "stop" || what === "restart"))
            root.ask(what === "stop" ? root.tr("Stop %1?").arg(s.name) : root.tr("Restart %1?").arg(s.name), s.vital, what === "stop" ? root.tr("Stop") : root.tr("Restart"), () => root.run(id, what, ["do", id, what]));
        else
            root.run(id, what, ["do", id, what]);
    }

    function end(id: string): void {
        const p = root.portById[id];
        if (!p || root.busy[id])
            return;
        const body = p.vital || root.tr("The port closes. What the program has not saved is lost.");
        root.ask(root.tr("End %1?").arg(p.program || p.name), body, root.tr("End program"), () => root.run(id, "end", ["end", id]));
    }

    function pin(id: string, on: bool): void {
        root.run(id, "pin", ["pin", id, on ? "on" : "off"]);
    }

    function ask(title: string, body: string, accept: string, yes: var): void {
        root.asking = { title: title, body: body, accept: accept, yes: yes };
    }

    function answer(yes: bool): void {
        const asked = root.asking;
        root.asking = null;
        if (yes && asked)
            asked.yes();
    }

    function run(id: string, what: string, args: var): void {
        root.error = "";
        root.busy = Object.assign({}, root.busy, { [id]: what });
        action.createObject(root, { ident: id, command: root.engine.concat(args) });
    }

    component Action: Process {
        id: one

        property string ident: ""

        running: true
        stderr: StdioCollector {
            id: said
        }
        onExited: code => {
            const left = Object.assign({}, root.busy);
            delete left[one.ident];
            root.busy = left;
            if (code)
                root.error = said.text.trim() || root.tr("That did not work.");
            if (source.running)
                source.write(`${one.ident}\n`);
            one.destroy();
        }
    }

    Component {
        id: action

        Action {}
    }

    function copy(text: string): void {
        Quickshell.clipboardText = text;
        root.copied(text);
    }

    // What another program on this computer has to be told
    function addressOf(p: var): string {
        const all = p.address === "0.0.0.0" || p.address === "::" || p.address === "::1" || p.address === "127.0.0.1";
        return p.url || `${all ? "localhost" : p.address.includes(":") ? `[${p.address}]` : p.address}:${p.port}`;
    }

    function copyAddress(id: string): void {
        if (root.portById[id])
            root.copy(root.addressOf(root.portById[id]));
    }

    function openWeb(id: string): void {
        const p = root.portById[id];
        if (p?.web)
            Qt.openUrlExternally(p.url);
    }

    // The folder with the file of the service, the file marked: modules/files, or else the usual opener
    function openFolder(id: string): void {
        const file = root.serviceById[id]?.file;
        if (file)
            Quickshell.execDetached(["sh", "-c", `"$1" --select "$2" || xdg-open "\${2%/*}"`, "sh", Quickshell.shellPath("../files/open"), file]);
    }

    function goToService(id: string): void {
        if (!root.serviceById[id])
            return;
        root.page = "services";
        root.query = root.kind = "";
        root.show = "all";
        root.selected = id;
    }

    function goToPort(id: string): void {
        if (!root.portById[id])
            return;
        root.page = "ports";
        root.query = root.reach = "";
        root.selectedPort = id;
    }

    // For ./open: an id, a unit or the number of a port. Waits for the first answer
    property string wanted: ""

    function goTo(what: string): void {
        root.wanted = what;
        if (!root.ready)
            return;
        root.wanted = "";
        const unit = what.includes(".") ? what : `${what}.service`;
        const s = root.serviceById[what] ?? root.services.find(x => x.unit === unit);
        const p = root.portById[what] ?? root.ports.find(x => String(x.port) === what);
        if (s)
            root.goToService(s.id);
        else if (p)
            root.goToPort(p.id);
        else
            root.error = root.tr("%1 is not there.").arg(what);
    }

    // --- Log ---

    function openLog(id: string): void {
        root.closeLog();
        root.logId = id;
        root.logLoading = true;
        journal.running = true;
    }

    function closeLog(): void {
        journal.running = false;
        root.logId = root.logQuery = root.logError = "";
        root.logLines = [];
        journal.waiting = [];
    }

    function logTime(line: var): string {
        const when = new Date(line.time * 1000);
        return Qt.formatDateTime(when, when.toDateString() === new Date().toDateString() ? "HH:mm:ss" : "d MMM HH:mm:ss");
    }

    function copyLog(): void {
        root.copy(root.shownLog.map(l => `${Qt.formatDateTime(new Date(l.time * 1000), "yyyy-MM-dd HH:mm:ss")} ${l.text}`).join("\n"));
    }

    Process {
        id: journal

        property var waiting: []

        command: root.engine.concat(["follow", root.logId, "500"])
        stdout: SplitParser {
            onRead: line => {
                journal.waiting.push(JSON.parse(line));
                gather.start();
            }
        }
        stderr: SplitParser {
            onRead: line => root.logError = line
        }
        onStarted: quiet.restart()
        onExited: root.logLoading = false
    }

    // Many lines come at once: one change of the list for all
    Timer {
        id: gather

        interval: 60
        onTriggered: {
            root.logLines = root.logLines.concat(journal.waiting).slice(-2000);
            journal.waiting = [];
            root.logLoading = false;
        }
    }

    // An empty log says nothing at all
    Timer {
        id: quiet

        interval: 1500
        onTriggered: root.logLoading = false
    }

    // --- Engine ---

    // Another program that prints the same, for looking at a face without systemd
    readonly property var engine: Quickshell.env("MUDA_SERVICES_ENGINE") ? [Quickshell.env("MUDA_SERVICES_ENGINE")] : ["python3", "-I", Qt.resolvedUrl("services.py").toString().replace("file://", "")]

    Process {
        id: source

        running: root.awake
        command: root.engine.concat(["watch"])
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.take(JSON.parse(line))
        }
        stderr: SplitParser {
            onRead: line => root.error = line
        }
        onExited: code => {
            if (code && root.awake) {
                root.ready = true;
                root.error = root.error || root.tr("The program that reads the services stopped.");
            }
        }
    }

    function take(message: var): void {
        const services = {}, ports = {};
        for (const p of message.ports)
            ports[p.id] = p;
        for (const s of message.services)
            services[s.id] = s;
        root.now = Date.now() / 1000;
        root.portById = ports;
        root.serviceById = services;
        root.ports = message.ports;
        root.services = message.services;
        root.summary = message.summary;
        root.ready = true;
        if (root.wanted)
            root.goTo(root.wanted);
    }
}
