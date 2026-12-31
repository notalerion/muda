// SPDX-License-Identifier: GPL-3.0-or-later
// Errors and numbers of the desktop, kept on this computer. modules/diagnostics/diagnostics.py does the work: one short
// run every five minutes; this has the clock, the words and lines for the pages, the last things done in the shell, and
// what the user reports (its window is shell/modules/feedback).
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    property string style: ""
    // Only the real shell writes things down
    property bool collects: false
    property var firstStart: null
    property bool locked: false
    property var occupied: () => false

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/diagnostics`
    // False when the module is not there
    property bool available: true
    property bool on: true

    // [{ id, k, what, where, detail, n, first, last, versions }], the newest first
    property var errors: []
    // Memory and processor of shell and Hyprland together: [[MB, %] or null], from old to new
    property var day: []
    property var week: []
    property string span: "day"
    readonly property var values: root.span === "week" ? root.week : root.day
    // The last sample, and the seconds the last start took
    property var now: null
    property var ready: null

    property bool failed: false
    property string message: ""
    // The last report
    property string file: ""

    function call(args: var, done: var): void {
        helper.call(args, said => {
            root.failed = !said.ok;
            root.message = said.ok ? "" : root.tr("That did not work: %1").arg(said.error ?? "");
            if (said.ok)
                done(said);
        }, null);
    }

    function load(): void {
        root.loadAlone();
        helper.call(["read"], said => {
            root.available = said.ok;
            if (!said.ok)
                return;
            root.on = said.on;
            root.errors = said.errors;
            root.day = said.day;
            root.week = said.week;
            root.now = said.now;
            root.ready = said.ready;
            root.reports = said.reports;
            root.canSend = said.canSend;
        }, null);
    }

    // What goes by itself (reports.py). Nothing does before toldAlone: a person has seen the sentence with the switch
    readonly property string aloneTitle: root.tr("Report what breaks")
    readonly property string aloneText: root.tr("When a part of Muda fails, this computer tells it by itself: which part, the line in our program, how often, and how the installation and updates went. With it go the version and style of Muda, the model of this computer, its graphics card and Wi-Fi chip. Never your name, your files, your windows, your networks or anything you wrote. It goes to a public box at ntfy.sh that anybody can read, and that service sees your internet address. This switch turns all of it off.")
    property bool sendsAlone: false
    property bool toldAlone: true
    readonly property int sentence: 3
    property var sentAlone: []
    property int waitingAlone: 0
    property bool telling: false
    property bool offered: false
    readonly property bool mustTell: root.collects && root.available && root.on && !root.toldAlone && root.firstStart?.read === true && root.firstStart.stored.wanted !== true && !root.firstStart.open

    property bool aloneWriting: false
    property var aloneWanted: null
    property var aloneAsked: null
    property bool aloneKnown: false
    property bool aloneAnswered: false
    property bool aloneLost: false
    // The card or the first start is open: what a person set there stays when it could not be kept, or the next OK would say what nobody chose
    readonly property bool aloneAsking: root.telling || Boolean(root.firstStart?.open)
    property bool aloneAskedThere: false

    onAloneAskingChanged: {
        if (!root.aloneAsking && root.aloneLost)
            root.loadAlone();
        else if (!root.aloneAskedThere)
            root.aloneLost = false;
    }

    function hearAlone(said: var): void {
        if (root.aloneWriting || root.aloneWanted !== null)
            return;
        if (root.aloneAsked !== null)
            root.judgeAlone(said);
        const stays = root.aloneLost && root.aloneAskedThere && (root.aloneAsking || !said.told);
        if (!said.ok)
            return;
        if (!stays)
            root.sendsAlone = said.send;
        root.toldAlone = said.told;
        root.sentAlone = said.sent;
        root.waitingAlone = said.waiting;
        root.aloneKnown = true;
    }

    // Kept is what the disk says. The card goes only then
    function judgeAlone(said: var): void {
        root.aloneLost = !(said.ok && said.told && said.send === root.aloneAsked);
        root.failed = root.aloneLost;
        root.message = root.aloneLost ? root.tr("That was not kept. Please try again") : "";
        if (root.aloneLost && !root.aloneAskedThere)
            root.sendsAlone = !root.aloneAsked;
        else if (!root.aloneLost && root.aloneAnswered)
            root.telling = false;
        root.aloneAsked = null;
        root.aloneAnswered = false;
    }

    function loadAlone(): void {
        alone.call(["read"], root.hearAlone, null);
    }

    function setSendsAlone(on: bool): void {
        root.sendsAlone = on;
        root.aloneWanted = on;
        root.aloneAskedThere = root.aloneAsking;
        root.writeAlone();
    }

    function writeAlone(): void {
        if (root.aloneWriting)
            return;
        root.aloneAsked = root.aloneWanted;
        root.aloneWanted = null;
        root.aloneWriting = true;
        alone.call(["switch", root.aloneAsked ? "on" : "off"], said => {
            root.aloneWriting = false;
            if (root.aloneWanted !== null)
                root.writeAlone();
            else if (said.ok)
                root.hearAlone(said);
            else
                root.loadAlone();
        }, null);
    }

    // OK or Next: what the switch shows is the answer, written each time. A switch that nobody saw is none
    function heardAlone(): void {
        if (!root.aloneKnown)
            return;
        root.aloneAnswered = true;
        root.setSendsAlone(root.sendsAlone);
    }

    function aloneState(report: var): string {
        return root.tr("Sent %1").arg(root.when(report.sent));
    }

    HelperProcess {
        id: alone

        limit: 20
        script: `file://${root.folder}/reports.py`
    }

    Timer {
        interval: 30000
        repeat: true
        running: root.mustTell && !root.offered && !root.locked
        onTriggered: {
            if (root.occupied())
                return;
            root.offered = true;
            root.aloneKnown = false;
            root.loadAlone();
            root.telling = true;
        }
    }

    function setOn(on: bool): void {
        root.call(["switch", on ? "on" : "off"], said => root.on = said.on);
    }

    function clear(): void {
        root.call(["clear"], () => root.load());
    }

    function report(): void {
        root.call(["report"], said => {
            root.file = said.path;
            root.message = root.tr("Saved in Documents: %1").arg(said.path.split("/").pop());
        });
    }

    function showReport(): void {
        Quickshell.execDetached([`${root.folder}/../files/open`, root.file]);
    }

    // --- The last things done in the shell, so that an error leads to its cause ---
    // Only names of ours: never what was typed, titles or files. In memory until the user logs out

    readonly property var panels: ({
            launcher: "Start",
            quickSettings: "quick settings",
            notifications: "notifications",
            power: "power menu",
            altTab: "Alt+Tab",
            taskView: "task view",
            widgets: "widgets",
            clipboard: "clipboard",
            emoji: "emoji",
            layouts: "keyboard layouts",
            screenshot: "screenshot",
            recorder: "screen recorder"
        })
    property var trail: []
    property var opened: []
    property bool begun: false

    // did("opened" or "closed", slot), or any other verb with a name of ours
    function did(what: string, name: string): void {
        if (!root.begun || !root.on)
            return;
        const called = Object.prototype.hasOwnProperty.call(root.panels, name) ? root.panels[name] : name;
        if (what === "opened")
            root.opened = [...root.opened.filter(p => p !== called), called];
        else if (what === "closed" && !root.opened.includes(called))
            return; // closed twice
        else if (what === "closed")
            root.opened = root.opened.filter(p => p !== called);
        root.trail = [...root.trail.slice(-59), { t: Date.now() / 1000, did: `${what} ${called}`, style: root.style, open: root.opened }];
        trailFile.setText(JSON.stringify(root.trail));
        if ((what === "opened" || what === "closed") && !lateness.running) {
            lateness.step = root.trail[root.trail.length - 1].t;
            lateness.began = Date.now();
            lateness.start();
        }
    }

    Timer {
        id: lateness

        property real step: 0
        property real began: 0

        interval: 100
        onTriggered: {
            const late = Date.now() - lateness.began - lateness.interval;
            if (late < 250 || late > 60000)
                return;
            root.trail = root.trail.map(s => s.t === lateness.step ? Object.assign({}, s, { late: Math.round(late) }) : s);
            trailFile.setText(JSON.stringify(root.trail));
        }
    }

    onStyleChanged: {
        if (root.style !== "") // for a moment, while the shell starts
            root.did("changed the style to", root.style);
    }
    Component.onCompleted: {
        if (!root.collects)
            return;
        try {
            root.trail = JSON.parse(trailFile.text());
        } catch (e) {}
        root.begun = true;
        root.did("started", "the shell");
    }

    FileView {
        id: trailFile

        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-trail.json`
        blockLoading: true
        printErrors: false
    }

    // --- What the user reports ---

    // The window
    property bool asking: false
    // Kept ones, the newest first: [{ id, state, made, sent, kind, text }]
    property var reports: []
    // There is a box to send to: a public one, or the address in diagnostics.json ("" for none)
    property bool canSend: false

    readonly property var kinds: [
        { id: "broken", name: root.tr("Does not work") },
        { id: "looks", name: root.tr("Looks wrong") },
        { id: "slow", name: root.tr("Slow") },
        { id: "idea", name: root.tr("Idea") }
    ]

    function ask(): void {
        root.load(); // whether it can be sent
        root.asking = true;
    }

    // done({ ok, shown, picture }): what would be sent, word for word. asked: { text, kind, recent, picture }
    function draft(asked: var, done: var): void {
        drafter.asked = JSON.stringify(asked);
        drafter.done = done;
        if (drafter.running)
            drafter.again = true;
        else
            drafter.running = true;
    }

    // done({ ok, path }), of the screen with this name
    function takePicture(screen: string, done: var): void {
        helper.call(["feedback", "picture", screen], done, null);
    }

    // The draft as it was shown; done({ ok, id })
    function keep(done: var): void {
        helper.call(["feedback", "keep"], said => {
            if (said.ok)
                root.reports = said.reports;
            done(said);
        }, null);
    }

    function discard(): void {
        helper.call(["feedback", "discard"], null, null);
    }

    function showOne(id: string, done: var): void {
        root.call(["feedback", "show", id], done);
    }

    function send(id: string): void {
        root.call(["feedback", "send", id], said => {
            root.reports = said.reports;
            root.message = root.tr("Sent");
        });
    }

    function remove(id: string): void {
        root.call(["feedback", "delete", id], said => root.reports = said.reports);
    }

    function reportTitle(report: var): string {
        return report.text || root.kindName(report.kind);
    }

    function kindName(kind: string): string {
        return ({ "does not work": root.tr("Does not work"), "looks wrong": root.tr("Looks wrong"), slow: root.tr("Slow"), idea: root.tr("Idea") })[kind] ?? kind;
    }

    function reportState(report: var): string {
        const state = report.state === "sent" ? root.tr("Sent %1").arg(root.when(report.sent)) : root.tr("Kept on this computer");
        return `${root.kindName(report.kind)}  ·  ${root.when(report.made)}  ·  ${state}`;
    }

    // The text goes through a pipe: the arguments of a program can be read by others
    Process {
        id: drafter

        property string asked: ""
        property var done: null
        property bool again: false

        command: ["python3", `${root.folder}/diagnostics.py`, "feedback", "draft"]
        stdinEnabled: true
        onStarted: {
            drafter.write(drafter.asked);
            drafter.stdinEnabled = false;
        }
        stdout: StdioCollector {
            id: drafted
        }
        onExited: { // qmllint disable signal-handler-parameters
            drafter.stdinEnabled = true;
            if (drafter.again) {
                drafter.again = false;
                Qt.callLater(() => drafter.running = true);
                return;
            }
            let said = { ok: false, error: "No answer" };
            try {
                said = JSON.parse(drafted.text);
            } catch (e) {}
            drafter.done?.(said);
        }
    }

    IpcHandler {
        target: "feedback"

        function open(): void {
            root.ask();
        }
    }

    // --- Words ---

    function title(error: var): string {
        if (error.k === "crash")
            return root.tr("%1 crashed").arg(error.what);
        if (error.k === "safe")
            return root.tr("Started in safe mode %1").arg(error.what);
        if (error.k === "gpu")
            return root.tr("Graphics card: %1").arg(error.what);
        if (error.k === "module")
            return root.tr("Module %1 does not work").arg(error.what);
        if (error.k === "update")
            return root.tr("The update stopped at %1").arg(error.what);
        if (error.k === "unit")
            return root.tr("The service %1 failed").arg(error.what);
        if (error.k === "config")
            return root.tr("Hyprland configuration: %1").arg(error.what);
        if (error.k === "programs")
            return root.tr("Programs of the first start could not be installed");
        if (error.k === "slow")
            return root.tr("The desktop was slow for long");
        return error.what;
    }

    function when(seconds: real): string {
        return Qt.formatDateTime(new Date(seconds * 1000), "d MMM yyyy, hh:mm");
    }

    function often(error: var): string {
        return error.n === 1 ? root.tr("Once") : root.tr("%1 times").arg(error.n);
    }

    // [{ title, text }]: what opens on a click
    function details(error: var): var {
        return [
            { title: root.tr("What"), text: root.title(error) },
            { title: root.tr("Where"), text: error.where },
            { title: root.tr("Details"), text: error.detail },
            { title: root.tr("First time"), text: root.when(error.first) },
            { title: root.tr("Last time"), text: root.when(error.last) },
            { title: root.tr("Version"), text: error.versions.join(", ") },
            { title: root.tr("Style"), text: error.context?.style ?? "" },
            { title: root.tr("Open"), text: (error.context?.open ?? []).join(", ") },
            { title: root.tr("Just before"), text: (error.context?.did ?? []).join("\n") }
        ].filter(d => d.text !== "");
    }

    readonly property string nowText: {
        const part = (name, use) => use ? `${name} ${use.mem === null ? "" : root.amount(0, use.mem) + ", "}${root.amount(1, use.cpu)}` : "";
        const all = root.now ? [part(root.tr("Shell"), root.now.shell), part("Hyprland", root.now.hyprland)] : [];
        if (root.ready !== null)
            all.push(root.tr("ready after %1 s").arg(root.ready));
        return all.filter(t => t !== "").join("  ·  ");
    }

    // --- Lines. which: 0 memory, 1 processor ---

    function amount(which: int, value: real): string {
        return which === 0 ? `${Math.round(value)} MB` : `${value.toFixed(1)} %`;
    }

    // The top of the picture: a quarter above the highest value
    function top(which: int): real {
        return Math.max(1, ...root.values.filter(v => v).map(v => v[which])) * 1.25;
    }

    // One line for each time without a break; where the computer was off there is none
    function lines(which: int, width: real, height: real): var {
        const step = width / Math.max(1, root.values.length), top = root.top(which), out = [];
        let line = null;
        root.values.forEach((v, i) => {
            if (!v) {
                line = null;
                return;
            }
            const y = height - 1 - v[which] / top * (height - 2);
            if (!line)
                out.push(line = [Qt.point(i * step, y)]);
            line.push(Qt.point((i + 1) * step, y));
        });
        return out;
    }

    // What the pointer is on, 0 to 1; without a pointer (-1) the average
    function reading(which: int, at: real): string {
        const known = root.values.filter(v => v);
        if (known.length === 0)
            return root.tr("Nothing yet");
        if (at < 0)
            return root.tr("%1 on average").arg(root.amount(which, known.reduce((sum, v) => sum + v[which], 0) / known.length));
        const index = Math.min(root.values.length - 1, Math.floor(at * root.values.length)), value = root.values[index];
        const length = root.span === "week" ? 604800 : 86400;
        const time = Qt.formatDateTime(new Date(Date.now() - length * 1000 * (1 - index / root.values.length)), root.span === "week" ? "ddd hh:mm" : "hh:mm");
        return `${time}  ${value ? root.amount(which, value[which]) : root.tr("off")}`;
    }

    HelperProcess {
        id: helper

        script: `file://${root.folder}/diagnostics.py`
    }

    FileView {
        path: `${String(Quickshell.env("MUDA_USER_DIR") || "") || `${String(Quickshell.env("XDG_CONFIG_HOME") || "") || `${Quickshell.env("HOME")}/.config`}/muda`}/diagnostics.json`
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text());
                root.on = kept.on !== false;
                root.toldAlone = kept.told === true && (kept.send === false || kept.heard >= root.sentence);
            } catch (e) {}
        }
        onLoadFailed: root.toldAlone = false
    }

    // The only clock. The first run comes a minute after the start, when that is over
    Timer {
        property bool first: true

        running: root.collects && root.on && root.available
        repeat: true
        interval: first ? 60000 : 300000
        onTriggered: {
            first = false;
            helper.call(["sample", root.style], null, null);
        }
    }
}
