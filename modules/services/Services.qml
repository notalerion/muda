// SPDX-License-Identifier: GPL-3.0-or-later
// Everything the window knows and does, for all styles: what services.py found, how it is searched,
// sorted and written, and what the buttons do. Draws nothing. What a face may use: README.md
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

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
    readonly property var shown: root.sorted(root.services.filter(s => root.fits(s)))
    readonly property var shownPorts: root.sortedPorts(root.ports.filter(p => root.portFits(p)))

    // --- What is going on ---
    property var busy: ({})                 // id -> what is being done with it
    property string error: ""               // the last thing that went wrong, in words
    property var asking: null               // { title, body, accept }: answer(true or false)

    property string logId: ""               // the service whose log is open
    property var logLines: []               // { time, level, text }
    property string logQuery: ""
    property string logError: ""
    property bool logLoading: false
    readonly property var shownLog: root.logQuery === "" ? root.logLines : root.logLines.filter(l => l.text.toLowerCase().includes(root.logQuery.toLowerCase()))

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

    function inTrouble(s: var): bool {
        return s.state === "failed" || s.state === "looping";
    }

    function has(words: string): bool {
        const text = words.toLowerCase();
        return root.query.toLowerCase().split(" ").every(w => text.includes(w));
    }

    function fits(s: var): bool {
        if (root.kind !== "" && s.kind !== root.kind)
            return false;
        if (root.show === "running" && s.state !== "running" && s.state !== "starting" || root.show === "failed" && !root.inTrouble(s) || root.show === "stopped" && s.state !== "stopped")
            return false;
        return root.query === "" || root.has(`${s.name} ${s.about} ${s.unit} ${s.program} ${s.ports.map(p => root.portById[p]?.port ?? "").join(" ")}`);
    }

    function portFits(p: var): bool {
        if (root.reach !== "" && (p.reach === "computer") !== (root.reach === "computer"))
            return false;
        return root.query === "" || root.has(`${p.port} ${p.protocol} ${p.address} ${p.name} ${p.program} ${root.serviceById[p.service]?.name ?? ""}`);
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
        const name = root.page === "ports" ? "portSort" : "sortBy";
        root.descending = root[name] === column && !root.descending;
        root[name] = column;
    }

    // Keyboard: one row up or down
    function move(step: int): void {
        const ports = root.page === "ports";
        const list = ports ? root.shownPorts : root.shown;
        if (!list.length)
            return;
        const at = list.indexOf(ports ? root.selectedPort : root.selected);
        const next = list[Math.max(0, Math.min(list.length - 1, at + step))];
        if (ports)
            root.selectedPort = next;
        else
            root.selected = next;
    }

    // --- Actions ---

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
            Quickshell.execDetached(["sh", "-c", `"$1" --select "$2" || xdg-open "\${2%/*}"`, "sh", Qt.resolvedUrl("../files/open").toString().replace("file://", ""), file]);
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
