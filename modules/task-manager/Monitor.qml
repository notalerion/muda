// SPDX-License-Identifier: GPL-3.0-or-later
// Everything the window knows and does, for all styles: the numbers of plugins/muda-core, how they are
// sorted, grouped and written, and what the buttons do. Draws nothing.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "kit"
import "kit/Find.js" as Find

Scope {
    id: root

    property bool awake: true
    property string ownName: root.tr("Task Manager")
    readonly property string askedPage: Quickshell.env("MUDA_TASK_PAGE") || ""
    property string page: pages.includes(askedPage) ? askedPage : options.startPage
    readonly property var pages: ["processes", "performance", "startup", "services"]

    property var facts: ({ model: "", sockets: 1, cores: 1, threads: 1, base: 0, caches: ({}), virtual: false })
    property var machine: null
    property var tasks: []
    property var startup: []
    property var services: []
    property string error: ""         // something was refused
    property var asking: null         // { title, body, accept, send }: sent only after a yes
    property var history: ({})        // name -> the last 61 values
    property int ticks: 0

    // --- Processes ---
    property string filter: ""
    property string sortBy: "name"
    property bool descending: false
    property bool byType: true
    property var expanded: ({})
    property string selected: ""
    readonly property var selectedRow: root.rows.find(r => r.key === root.selected) ?? null

    // --- Performance ---
    property string device: "cpu"
    readonly property var devices: root.page === "performance" && root.machine?.full ? root.describe(root.machine) : []
    readonly property var current: root.devices.find(d => d.id === root.device) ?? root.devices[0] ?? null
    onDeviceChanged: if (root.page === "performance") root.tellPage()

    // --- Startup and services ---
    property string selectedStartup: ""
    property string selectedService: ""
    readonly property var startupEntry: root.startup.find(s => s.id === root.selectedStartup) ?? null
    readonly property var unit: root.services.find(s => root.serviceKey(s) === root.selectedService) ?? null
    readonly property var verbs: [["start", root.tr("Start")], ["stop", root.tr("Stop")], ["restart", root.tr("Restart")]]
        .map(([verb, word]) => ({ verb, word }))

    function canService(verb: string): bool {
        return root.unit !== null && (verb === "start") !== (root.unit.state === "active");
    }

    // The rows of these two pages: { key, name, about, state, on, alarm, icon }
    readonly property bool listsStartup: root.page === "startup"
    readonly property string listed: root.listsStartup ? root.selectedStartup : root.selectedService
    readonly property string nothingListed: root.listsStartup ? root.tr("There are no startup apps to show.") : root.tr("There are no services to show.")
    readonly property var list: root.listsStartup ? root.shownStartup.map(s => ({
                key: s.id, name: s.name, about: [s.cost || s.on ? `${root.tr("Slows the start")}: ${root.costWord(s)}` : "", s.comment || s.command].filter(Boolean).join(" · "), on: s.on, alarm: false, state: root.startupWord(s), icon: root.startupPicture(s)
            })) : root.page === "services" ? root.shownServices.map(s => ({
                key: root.serviceKey(s), name: root.shortName(s), about: s.about, on: s.state === "active", alarm: s.state === "failed", state: root.serviceWord(s), icon: ""
            })) : []

    function choose(key: string): void {
        if (root.listsStartup)
            root.selectedStartup = key;
        else
            root.selectedService = key;
    }

    function serviceKey(s: var): string {
        return `${s.user ? "user" : "system"}|${s.name}`;
    }

    function shortName(s: var): string {
        return s.name.replace(/\.service$/, "");
    }

    function serviceWord(s: var): string {
        return s.state === "failed" ? root.tr("Failed") : s.sub === "running" ? root.tr("Running") : s.state === "active" ? root.tr("Done") : root.tr("Stopped");
    }

    function startupWord(s: var): string {
        return s.on ? root.tr("Enabled") : root.tr("Disabled");
    }

    readonly property var costs: ["little", "some", "much"]

    function costWord(s: var): string {
        const words = { little: root.tr("Little"), some: root.tr("Some"), much: root.tr("Much") };
        return words[s.cost] ?? (s.on ? root.tr("Not measured yet") : "");
    }

    readonly property alias options: options

    // All words pass here, so tools/words finds them
    function tr(text: string): string {
        return text;
    }

    function pageTitle(name: string): string {
        return ({
                processes: root.tr("Processes"),
                performance: root.tr("Performance"),
                startup: root.tr("Startup apps"),
                services: root.tr("Services"),
                settings: root.tr("Settings")
            })[name] ?? "";
    }

    onErrorChanged: gone.restart()

    Timer {
        id: gone

        interval: 6000
        onTriggered: root.error = ""
    }

    function send(message: var): void {
        if (source.running)
            source.write(JSON.stringify(message) + "\n");
    }

    function tellPage(): void {
        root.send({ do: "view", page: root.awake && options.interval > 0 ? root.page : "", device: root.device, interval: options.interval || 1 });
    }

    onPageChanged: {
        root.filter = "";
        root.tellPage();
    }
    onAwakeChanged: root.tellPage()

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/muda/task-manager.json`
        blockLoading: true
        printErrors: false

        JsonAdapter {
            id: options

            property string startPage: "processes"
            property real interval: 1

            onStartPageChanged: options.save()
            onIntervalChanged: {
                options.save();
                root.tellPage();
            }

            property bool ready: false
            function save(): void {
                if (options.ready)
                    optionsFile.writeAdapter();
            }
        }

        id: optionsFile
        onLoaded: Qt.callLater(() => {
            if (!root.pages.includes(root.askedPage) && root.pages.includes(options.startPage))
                root.page = options.startPage;
            options.ready = true;
        })
        onLoadFailed: options.ready = true
    }

    Process {
        id: source

        running: true
        command: [Quickshell.shellPath("../../build/plugins/muda-core"), "task-monitor"]
        stdinEnabled: true
        onStarted: root.tellPage()
        stdout: SplitParser {
            onRead: line => root.take(JSON.parse(line))
        }
        onExited: code => root.error = root.tr("The program that reads the numbers stopped (%1).").arg(code)
        // One that is not there ends without onExited
        onRunningChanged: {
            if (!running && !root.error)
                root.error = root.tr("The program that reads the numbers stopped (%1).").arg(127);
        }
    }

    function take(message: var): void {
        switch (message.kind) {
        case "facts":
            root.facts = message;
            break;
        case "machine":
            if (message.full)
                root.remember(message);
            root.machine = message;
            if (message.full)
                root.ticks += 1;
            break;
        case "tasks":
            root.tasks = message.items;
            break;
        case "startup":
            root.startup = message.items;
            break;
        case "services":
            root.services = message.items;
            break;
        case "denied":
            root.error = root.tr("Access is denied: %1 belongs to another user.").arg(message.names.join(", "));
            break;
        case "error":
            root.error = message.text;
            break;
        }
    }

    // --- The last minute ---

    function remember(m: var): void {
        const next = {};
        const add = (name, value) => {
            const old = root.history[name] ?? [];
            next[name] = [...old.slice(-60), value];
        };
        add("cpu", m.cpu);
        add("memory", 100 * m.memory.used / m.memory.total);
        for (const d of m.disks) {
            add(`disk-${d.name}`, d.active);
            add(`disk-${d.name}-read`, d.read);
            add(`disk-${d.name}-write`, d.write);
        }
        for (const n of m.nets) {
            add(`net-${n.name}-receive`, n.receive * 8);
            add(`net-${n.name}-send`, n.send * 8);
        }
        m.gpus.forEach((g, i) => {
            add(`gpu-${i}`, g.busy);
            add(`gpu-${i}-memory`, g.vramTotal ? 100 * g.vramUsed / g.vramTotal : 0);
        });
        root.history = next;
    }

    // --- Numbers as text ---

    function percent(value: real): string {
        return `${Math.round(value)}%`;
    }

    function smallPercent(value: real): string {
        return value < 0.05 ? "0%" : `${root.decimal(value, 1)}%`;
    }

    function megabytes(bytes: real): string {
        return `${root.decimal(bytes / 1048576, 1)} MB`;
    }

    function size(bytes: real): string {
        return Size.words(bytes);
    }

    function inGb(bytes: real): string {
        return root.decimal(bytes / 1073741824, 1);
    }

    function decimal(value: real, digits: int): string {
        return value.toLocaleString(Qt.locale(), "f", digits);
    }

    function perSecond(bytes: real): string {
        return bytes >= 1048576 ? `${root.decimal(bytes / 1048576, 1)} MB/s` : `${Math.round(bytes / 1024)} KB/s`;
    }

    function bits(value: real): string {
        for (const [unit, step] of [["Gbps", 1e9], ["Mbps", 1e6]]) {
            if (value >= step)
                return `${root.decimal(value / step, 1)} ${unit}`;
        }
        return `${root.decimal(value / 1000, value > 0 && value < 1e5 ? 1 : 0)} Kbps`;
    }

    function ghz(hertz: real): string {
        return `${root.decimal(hertz / 1e9, 2)} GHz`;
    }

    function duration(seconds: int): string {
        const two = n => String(Math.floor(n)).padStart(2, "0");
        return `${Math.floor(seconds / 86400)}:${two(seconds % 86400 / 3600)}:${two(seconds % 3600 / 60)}:${two(seconds % 60)}`;
    }

    readonly property var powerWords: [root.tr("Very low"), root.tr("Low"), root.tr("Moderate"), root.tr("High"), root.tr("Very high")]

    function load(row: var, column: string): real {
        if (column === "card")
            return Math.max(-1, root.cards.findIndex(c => c.slot === row.card));
        return column === "power" ? row.cpu + row.gpu : row[column];
    }

    function cell(row: var, column: string): string {
        const value = root.load(row, column);
        switch (column) {
        case "card":
            return root.cardName(row.card ?? "");
        case "power":
            return root.powerWords[root.heat(row, column)];
        case "cpu":
        case "gpu":
            return root.smallPercent(value);
        case "mem":
            return root.megabytes(value);
        case "disk":
            return value < 52429 ? "0 MB/s" : `${root.decimal(value / 1048576, 1)} MB/s`;
        case "net":
            return value * 8 < 50000 ? "0 Mbps" : `${root.decimal(value * 8 / 1e6, 1)} Mbps`;
        }
        return "";
    }

    // How strong the colour behind a number is, 0 to 4
    function heat(row: var, column: string): int {
        const steps = ({
                cpu: [1, 5, 20, 50],
                gpu: [1, 10, 30, 60],
                mem: [268435456, 2147483648, 4294967296, 8589934592],
                disk: [1048576, 10485760, 52428800, 209715200],
                net: [12500, 1250000, 6250000, 25000000],
                power: [1, 5, 15, 35],
                card: []
            })[column];
        return steps.filter(s => root.load(row, column) >= s).length;
    }

    readonly property var cards: root.machine?.cards ?? []

    function cardName(slot: string): string {
        const at = root.cards.findIndex(c => c.slot === slot);
        if (at < 0)
            return "";
        const maker = c => c.name.split(" ")[0];
        return root.cards.filter(c => maker(c) === maker(root.cards[at])).length > 1 ? root.tr("GPU %1").arg(at) : maker(root.cards[at]);
    }

    readonly property var columns: [
        { id: "cpu", title: root.tr("CPU"), total: root.machine ? root.percent(root.machine.cpu) : "" },
        { id: "mem", title: root.tr("Memory"), total: root.machine ? root.percent(100 * root.machine.memory.used / root.machine.memory.total) : "" },
        { id: "disk", title: root.tr("Disk"), total: root.machine ? root.percent(Math.max(0, ...root.machine.disks.map(d => d.active))) : "" },
        { id: "net", title: root.tr("Network"), total: root.machine ? root.percent(Math.max(0, ...root.machine.nets.map(n => n.speed ? 800 * Math.max(n.receive, n.send) / (n.speed * 1e6) : 0))) : "" },
        { id: "gpu", title: root.tr("GPU"), total: root.machine?.gpus.length ? root.percent(Math.max(...root.machine.gpus.map(g => g.busy))) : "" },
        { id: "card", title: root.tr("GPU engine"), total: "" },
        { id: "power", title: root.tr("Power"), total: "" }
    ].filter(c => c.id === "card" ? root.cards.length > 1 : c.id === "power" ? UPower.displayDevice.isLaptopBattery : c.id !== "gpu" || c.total !== "")

    // --- Names and icons: from the desktop entries, so a style's own names show here too ---

    // Quickshell looks through them all again whenever a file comes or goes in the home folder, and tells it for each one: taken
    // here once, at the end
    property var entries: []
    Component.onCompleted: root.entries = [...DesktopEntries.applications.values]
    Connections {
        target: DesktopEntries

        function onApplicationsChanged(): void {
            root.entries = [...DesktopEntries.applications.values];
        }
    }

    property var entryCache: ({})
    readonly property var entryByProgram: {
        const found = {};
        for (const entry of root.entries) {
            const words = String(entry.command[0] ?? "").endsWith("/graphics/run") ? entry.command.slice(entry.command.indexOf("--") + 1) : entry.command;
            const program = String(words[0] ?? "").split("/").pop();
            // A program with many entries, or one that only runs others, says nothing about the app
            if (program && !/^(sh|bash|zsh|env|sudo|pkexec|python[\d.]*|perl|node|java|electron\d*|flatpak|xdg-open)$/.test(program))
                found[program] = program in found ? null : entry;
        }
        return found;
    }
    onEntryByProgramChanged: {
        root.entryCache = ({});
        root.pictureCache = ({});
    }

    function entryOf(task: var): var {
        const key = `${task.class ?? ""}/${task.name}`;
        if (!(key in root.entryCache))
            root.entryCache[key] = (task.class ? DesktopEntries.heuristicLookup(task.class) : null) ?? root.entryByProgram[task.name] ?? null;
        return root.entryCache[key];
    }

    property var pictureCache: ({})
    Connections {
        target: Pictures

        function onListChanged(): void {
            root.pictureCache = ({});
        }
    }
    property list<string> styles: []   // the style a user's own one is made from, then the style itself
    property string programIcon: ""    // for programs without a picture, when the owner's import has none

    component RoleFile: FileView {
        property var roles: ({})

        printErrors: false
        onPathChanged: roles = {}
        onLoaded: {
            try {
                roles = JSON.parse(text()).roles ?? {};
            } catch (e) {
                roles = {};
            }
        }
    }

    readonly property string shippedStyles: `${Quickshell.shellDir}/../apps/styles`
    readonly property string userStyles: `${Quickshell.env("MUDA_USER_DIR") || `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/muda`}/modules/apps/styles`

    RoleFile {
        id: baseRoles

        path: root.styles.length ? `${root.shippedStyles}/${root.styles[0]}.json` : ""
    }

    RoleFile {
        id: ownRoles

        path: root.styles.length ? `${root.userStyles}/${root.styles[root.styles.length - 1]}.json` : ""
    }

    // Window class -> name of the app in this style, such as Notepad. As identity() in the shell's
    // apps.qml: the first installed program of a role has its name, a second one keeps its own
    readonly property var styleNames: {
        const names = {};
        // Read as a list and not with byId(), so that this runs again when the entries are loaded
        const installed = new Set(root.entries.map(e => e.id.toLowerCase()));
        for (const role of new Set([...Object.keys(baseRoles.roles), ...Object.keys(ownRoles.roles)])) {
            const spec = Object.assign({}, baseRoles.roles[role], ownRoles.roles[role]);
            const ids = (spec.desktopIds ?? []).map(id => id.toLowerCase());
            const winner = ids.find(id => id === "muda-settings" || installed.has(id)) ?? "";
            if (!spec.name || spec.preserveOriginal)
                continue;
            for (const key of [...ids, ...(spec.wmClasses ?? []).map(c => c.toLowerCase())]) {
                const id = ids.includes(key) ? key : Pictures.idOf(key).toLowerCase();
                if (id === winner || !ids.includes(id))
                    names[key] = spec.name;
            }
        }
        return names;
    }

    function nameOf(task: var): string {
        if (task.class === "muda-task-manager")
            return root.ownName;
        return root.styleNames[String(task.class ?? "").toLowerCase()] || root.entryOf(task)?.name || task.name;
    }

    function iconOf(task: var): string {
        const key = `${task.class ?? ""}/${task.name}`;
        if (!(key in root.pictureCache))
            root.pictureCache[key] = task.class === "muda-task-manager" ? root.ownIcon : root.styled(Pictures.program(task.class ?? "", root.entryOf(task)?.icon ?? ""));
        return root.pictureCache[key];
    }

    function startupPicture(entry: var): string {
        return root.styled(Pictures.program(entry.id, entry.icon));
    }

    // A style with an icon set of its own, as nothing, shows no picture from outside it
    function styled(picture: string): string {
        const set = /\/Muda-Nothing(-Light)?\//;
        return picture && (!set.test(root.genericIcon) || set.test(picture)) ? picture : root.genericIcon;
    }

    readonly property string ownIcon: root.styled(Pictures.program("muda-task-manager", "utilities-system-monitor"))
    readonly property string genericIcon: Pictures.generic.includes("/private/windows-icons/") || !root.programIcon ? Pictures.generic : root.programIcon
    onGenericIconChanged: root.pictureCache = ({})

    // --- Rows of the process list ---

    function sort(by: string): void {
        // As in Windows: a number starts with the largest, a name with A
        root.descending = root.sortBy === by ? !root.descending : by !== "name";
        root.sortBy = by;
    }

    function toggle(key: string): void {
        const next = Object.assign({}, root.expanded);
        if (next[key])
            delete next[key];
        else
            next[key] = true;
        root.expanded = next;
    }

    function expandAll(open: bool): void {
        const next = {};
        if (open)
            root.tasks.filter(t => t.parts.length > 1 || t.titles.length > 0).forEach(t => next[`${t.pid}:${t.start}`] = true);
        root.expanded = next;
    }

    readonly property var shownServices: Find.find(root.services, root.filter, s => `${s.name} ${s.about}`)
    readonly property var shownStartup: Find.find(root.startup, root.filter, s => s.name)
    readonly property var rows: {
        const all = root.tasks.map(t => Object.assign({ key: `${t.pid}:${t.start}`, label: root.nameOf(t) }, t));
        const numbered = all.filter(t => t.parts.some(p => String(p.pid) === root.filter.trim()));
        const list = [...new Set([...numbered, ...Find.find(all, root.filter, t => `${t.label} ${t.name}`)])];
        const sign = root.descending ? -1 : 1;
        const byName = (a, b) => a.label.toLowerCase() < b.label.toLowerCase() ? -1 : a.label.toLowerCase() > b.label.toLowerCase() ? 1 : a.pid - b.pid;
        list.sort((a, b) => sign * (root.sortBy === "name" ? byName(a, b) : root.load(a, root.sortBy) - root.load(b, root.sortBy)) || byName(a, b));

        const out = [];
        const add = task => {
            const open = Boolean(root.expanded[task.key]);
            const icon = root.iconOf(task);
            out.push(Object.assign({ type: "task", icon: icon, open: open, count: task.parts.length, canOpen: task.parts.length > 1 || task.titles.length > 0 }, task));
            if (!open)
                return;
            task.titles.forEach((title, i) => out.push({ type: "window", icon: icon, key: `${task.key}/w${i}`, label: title, pid: task.pid, start: task.start }));
            if (task.parts.length > 1)
                task.parts.forEach(p => out.push(Object.assign({ type: "part", icon: p.name === task.name ? icon : root.iconOf(p), key: `${task.key}/${p.pid}:${p.start}`, label: p.name, mine: task.mine, critical: task.critical, exe: task.exe }, p)));
        };
        if (root.sortBy !== "name" || !root.byType) {
            list.forEach(add);
            return out;
        }
        for (const [kind, title] of [["app", root.tr("Apps")], ["background", root.tr("Background processes")], ["system", root.tr("System processes")]]) {
            const members = list.filter(t => t.kind === kind);
            if (members.length === 0)
                continue;
            out.push({ type: "head", key: `head-${kind}`, label: `${title} (${members.length})` });
            members.forEach(add);
        }
        return out;
    }

    function move(by: int): void {
        const list = root.rows.filter(r => r.type !== "head");
        const at = list.findIndex(r => r.key === root.selected);
        const next = list[Math.max(0, Math.min(list.length - 1, at + by))];
        if (next)
            root.selected = next.key;
    }

    // --- Ending a task ---

    readonly property bool canEnd: root.selectedRow !== null && root.selectedRow.type !== "head"

    function endSelected(): void {
        root.end(root.selected);
    }

    function end(key: string): void {
        const row = root.rows.find(r => r.key === key);
        if (!row || row.type === "head")
            return;
        const members = row.type === "task" ? row.parts : [row];
        const task = root.tasks.find(t => row.key.startsWith(`${t.pid}:${t.start}`)) ?? row;
        const order = { do: "end", tasks: members.map(p => [p.pid, p.start]) };
        if (!task.mine || task.critical)
            root.ask(row.label, !task.mine, root.tr("End process"), order);
        else
            root.send(order);
    }

    function ask(name: string, system: bool, accept: string, order: var): void {
        root.asking = {
            title: root.tr("Do you want to end %1?").arg(name),
            body: system ? root.tr("It belongs to the system. Ending it can make the computer unstable or shut it down.") : root.tr("Your session needs it. Ending it can close the desktop, and you lose what is not saved."),
            accept: accept,
            send: order
        };
    }

    function answer(yes: bool): void {
        const order = root.asking?.send;
        root.asking = null;
        if (yes && order)
            root.send(order);
    }

    function pressed(key: int): bool {
        const does = root.page !== "processes" ? null : ({ [Qt.Key_Delete]: () => root.endSelected(), [Qt.Key_Down]: () => root.move(1), [Qt.Key_Up]: () => root.move(-1) })[key];
        if (does)
            does();
        return Boolean(does);
    }

    function openLocation(row: var): void {
        const folder = String(row?.exe ?? "").replace(/\/[^/]*$/, "");
        if (folder)
            Quickshell.execDetached([Quickshell.shellPath("../files/open"), folder]);
    }

    // The program that also has open ports, logs and who starts by itself
    function openServices(): void {
        const id = root.selectedService.split("|");
        Quickshell.execDetached([Quickshell.shellPath("../services/open"), id.length > 1 ? `${id[0]}:${id[1]}` : ""]);
    }

    function runNew(command: string): void {
        if (command.trim() !== "")
            Quickshell.execDetached(["sh", "-c", command]);
    }

    function setStartup(id: string, on: bool): void {
        root.send({ do: "startup", id: id, on: on });
    }

    function service(verb: string): void {
        const s = root.unit;
        if (!s)
            return;
        const order = { do: "service", name: s.name, user: s.user, verb: verb };
        if (verb !== "start" && s.critical)
            root.ask(root.shortName(s), !s.user, root.verbs.find(v => v.verb === verb).word, order);
        else
            root.send(order);
    }

    // --- Performance: one description that every style draws ---
    // note: a sentence above the graphs, or nothing. graphs: { label, top, bottom, max, lines: [{ values, dashed }] }; big: [label, value]; small: the same

    function roundUp(value: real): real {
        for (const step of [1e5, 5e5, 1e6, 5e6, 1e7, 5e7, 1e8, 5e8, 1e9])
            if (value <= step)
                return step;
        return 1e10;
    }

    readonly property int looksBeforeWord: 10 // seconds: the start of a program makes a short peak

    function span(seconds: real): string {
        return seconds < 120 ? root.tr("%1 s").arg(Math.round(seconds)) : root.tr("%1 min").arg(Math.round(seconds / 60));
    }

    function heldBack(held: var): string {
        if (!held?.much || held.over < root.looksBeforeWord)
            return "";
        const long = root.tr("The processor holds back because it is hot: %1 of the last %2.").arg(root.span(held.seconds)).arg(root.span(held.over));
        return `${long} ${root.tr("Keep the openings free, put the computer on something hard, or choose a quieter power mode.")}`;
    }

    function describe(m: var): var {
        const h = root.history;
        const minute = root.tr("60 seconds");
        const out = [];
        const caches = root.facts.caches ?? {};
        out.push({
            id: "cpu", kind: "cpu", title: root.tr("CPU"), about: root.facts.model, note: root.heldBack(m.held), value: m.cpu, lines: [`${root.percent(m.cpu)}  ${root.ghz(m.speed)}`],
            graphs: [{ label: root.tr("% Utilization"), top: "100%", bottom: minute, max: 100, lines: [{ values: h["cpu"] ?? [] }] }],
            big: [[root.tr("Utilization"), root.percent(m.cpu)], [root.tr("Speed"), root.ghz(m.speed)], null, [root.tr("Processes"), m.processes], [root.tr("Threads"), m.threads], [root.tr("Handles"), m.handles], [root.tr("Up time"), root.duration(m.uptime)]],
            small: [[root.tr("Base speed:"), root.ghz(root.facts.base)], [root.tr("Sockets:"), root.facts.sockets], [root.tr("Cores:"), root.facts.cores], [root.tr("Logical processors:"), root.facts.threads], [root.tr("Virtualization:"), root.facts.virtual ? root.tr("Enabled") : root.tr("Disabled")], ...["1", "2", "3"].filter(l => caches[l]).map(l => [root.tr("L%1 cache:").arg(l), root.size(caches[l])])]
        });
        const mem = m.memory;
        const used = 100 * mem.used / mem.total;
        out.push({
            id: "memory", kind: "memory", title: root.tr("Memory"), about: root.size(mem.total), value: used,
            lines: [`${root.inGb(mem.used)}/${root.size(mem.total)} (${root.percent(used)})`],
            graphs: [{ label: root.tr("Memory usage"), top: root.size(mem.total), bottom: minute, max: 100, lines: [{ values: h["memory"] ?? [] }] }],
            parts: [mem.used / mem.total, mem.modified / mem.total, Math.max(0, mem.cached - mem.modified) / mem.total, mem.free / mem.total],
            big: [[root.tr("In use"), root.size(mem.used)], [root.tr("Available"), root.size(mem.available)], null, [root.tr("Committed"), `${root.inGb(mem.committed)}/${root.size(mem.limit)}`], [root.tr("Cached"), root.size(mem.cached)], null, [root.tr("Paged pool"), root.size(mem.slab)], [root.tr("Non-paged pool"), root.size(mem.fixed)]],
            small: mem.swapTotal ? [[root.tr("Swap in use:"), root.size(mem.swapUsed)], [root.tr("Swap size:"), root.size(mem.swapTotal)]] : []
        });
        m.disks.forEach((d, i) => {
            const read = h[`disk-${d.name}-read`] ?? [], write = h[`disk-${d.name}-write`] ?? [];
            const max = [1e5, 5e5, 1e6, 5e6, 1e7, 5e7, 1e8, 5e8, 1e9, 5e9, 1e10].find(s => s >= Math.max(...read, ...write)) ?? 1e11;
            out.push({
                id: `disk-${d.name}`, kind: "disk", title: d.mounts.length ? root.tr("Disk %1 (%2)").arg(i).arg(d.mounts[0]) : root.tr("Disk %1").arg(i), about: d.model, value: d.active, lines: [d.type, root.percent(d.active)],
                graphs: [{ label: root.tr("Active time"), top: "100%", bottom: minute, max: 100, lines: [{ values: h[`disk-${d.name}`] ?? [] }] }, { label: root.tr("Disk transfer rate"), top: `${max >= 1e6 ? max / 1e6 + " MB/s" : max / 1e3 + " KB/s"}`, bottom: minute, max: max, low: true, lines: [{ values: read }, { values: write, dashed: true }] }],
                big: [[root.tr("Active time"), root.percent(d.active)], [root.tr("Average response time"), `${d.response} ms`], null, [root.tr("Read speed"), root.perSecond(d.read)], [root.tr("Write speed"), root.perSecond(d.write)]],
                small: [[root.tr("Capacity:"), root.size(d.size)], [root.tr("Device:"), d.name], [root.tr("System disk:"), d.system ? root.tr("Yes") : root.tr("No")], [root.tr("Type:"), d.type]]
            });
        });
        for (const n of m.nets) {
            const receive = h[`net-${n.name}-receive`] ?? [], send = h[`net-${n.name}-send`] ?? [];
            const max = root.roundUp(Math.max(...receive, ...send));
            const title = n.wifi ? root.tr("Wi-Fi") : root.tr("Ethernet");
            out.push({
                id: `net-${n.name}`, kind: "net", title: title, about: n.adapter, value: 100 * Math.max(n.receive, n.send) * 8 / max, lines: [n.name, root.tr("S: %1 R: %2").arg(root.bits(n.send * 8)).arg(root.bits(n.receive * 8))],
                graphs: [{ label: root.tr("Throughput"), top: root.bits(max).replace(".0", ""), bottom: minute, max: max, lines: [{ values: receive }, { values: send, dashed: true }] }],
                big: [[root.tr("Send"), root.bits(n.send * 8)], null, [root.tr("Receive"), root.bits(n.receive * 8)]],
                small: [[root.tr("Adapter name:"), n.name], [root.tr("Connection type:"), title], ...(n.speed ? [[root.tr("Link speed:"), root.bits(n.speed * 1e6).replace(".0", "")]] : []), ...(n.address ? [[root.tr("IPv4 address:"), n.address]] : []), ...(n.signal >= 0 ? [[root.tr("Signal strength:"), root.percent(n.signal)]] : [])]
            });
        }
        m.gpus.forEach((g, i) => out.push({
            id: `gpu-${i}`, kind: "gpu", title: root.tr("GPU %1").arg(i), about: g.name, value: g.busy, lines: [g.name, g.temp ? `${root.percent(g.busy)}  (${g.temp} °C)` : root.percent(g.busy)],
            graphs: [{ label: root.tr("% Utilization"), top: "100%", bottom: minute, max: 100, lines: [{ values: h[`gpu-${i}`] ?? [] }] }, { label: root.tr("Dedicated GPU memory usage"), top: root.size(g.vramTotal), bottom: minute, max: 100, low: true, lines: [{ values: h[`gpu-${i}-memory`] ?? [] }] }],
            big: [[root.tr("Utilization"), root.percent(g.busy)], [root.tr("Dedicated GPU memory"), `${root.inGb(g.vramUsed)}/${root.size(g.vramTotal)}`], null, [root.tr("GPU memory"), `${root.inGb(g.vramUsed + g.sharedUsed)}/${root.size(g.vramTotal + g.sharedTotal)}`], [root.tr("Shared GPU memory"), `${root.inGb(g.sharedUsed)}/${root.size(g.sharedTotal)}`]],
            small: [[root.tr("Driver:"), g.driver], ...(g.temp ? [[root.tr("Temperature:"), `${g.temp} °C`]] : [])]
        }));
        return out;
    }
}
