// SPDX-License-Identifier: GPL-3.0-or-later
// Printers of CUPS (printers.py), and a notice when a job of this person stands still. CUPS says on the system bus that
// something happened; the list itself is asked for then, and while a page holds it with watch(true).
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services
import Caelestia.I18n

Scope {
    id: root

    required property var openQueue
    required property var security

    // "" not asked yet, "missing" (CUPS is not installed), "off" (it does not run) or "on"
    property string state: ""
    // [{ name, title, where, status: ready | printing | stopped, reason, blocked, default, jobs: [{ id, user, mine, size, when }] }]
    // reason: in words, "" when all is well
    property var printers: []
    // { name of a printer: { sides, colour, paper } }, each { value, can }, once asked with askChoices(name)
    property var choices: ({})
    // [{ name, uri, where }] around here, not set up yet
    property var found: []
    // "" not looked yet, "home", or why the network was not asked: "public", "unknown", "hidden", "tunnel", "none"
    property string place: ""
    property string searchedIn: ""
    readonly property bool mayCallHome: !root.finding && ["public", "unknown"].includes(root.place)
    // What to know about the last search, "" when there is nothing to say
    readonly property string sentence: root.finding || root.place === "" ? "" : ({
            public: Tr.tr("This network is called public, so nothing in it is looked for. At home, say that it is yours."),
            unknown: Tr.tr("Printers in a network are only looked for at home. Is this your home network?"),
            hidden: Tr.tr("Security hides the name of this computer, so nothing in the network is looked for. An address typed by hand works."),
            tunnel: Tr.tr("Everything goes through a tunnel now, so a printer in this network cannot be reached."),
            none: Tr.tr("This computer is in no network. A printer on a cable is found without one."),
            home: root.found.length > 0 ? "" : Tr.tr("No new printer found. Is it on, and in the same network as this computer? A guest network keeps them apart.")
        })[root.place] ?? ""
    readonly property bool finding: helper.running === "find"
    readonly property bool busy: [helper, account].some(one => one.busy && !["", "list", "find", "choices"].includes(one.running))
    property string error: ""
    property int watchers: 0
    property bool held: false
    // { name of a printer: the reason that was told }
    property var told: ({})

    readonly property var reasons: ({
            open: Tr.tr("A door or cover is open"),
            jam: Tr.tr("Paper is stuck"),
            paper: Tr.tr("No paper"),
            full: Tr.tr("The output tray is full"),
            ink: Tr.tr("No ink or toner"),
            waste: Tr.tr("The container for used ink is full"),
            unreached: Tr.tr("The printer cannot be reached. Is it on and in the same network?"),
            program: Tr.tr("A program that this printer needs is not installed"),
            inkLow: Tr.tr("Ink or toner is running low"),
            paperLow: Tr.tr("Paper is running low"),
            stopped: Tr.tr("The printer has stopped")
        })

    readonly property var wordsOfChoices: ({
            sides: { title: Tr.tr("Both sides of the paper"), one: Tr.tr("One side only"), long: Tr.tr("Both, long edge"), short: Tr.tr("Both, short edge") },
            colour: { title: Tr.tr("Color"), colour: Tr.tr("In color"), grey: Tr.tr("In grey") },
            paper: {
                title: Tr.tr("Size of the paper"), B4: "B4 (JIS)", B5: "B5 (JIS)", "4x6": "4 × 6 in", "5x7": "5 × 7 in",
                EnvDL: Tr.tr("Envelope %1").arg("DL"), EnvC5: Tr.tr("Envelope %1").arg("C5"), Env10: Tr.tr("Envelope %1").arg("10")
            }
        })

    // [{ way, title, value, items: [{ text, value }] }], only what this printer can
    function choiceRows(name: string): var {
        const said = root.choices[name] ?? {};
        return Object.keys(root.wordsOfChoices).filter(way => said[way]).map(way => {
            const words = root.wordsOfChoices[way];
            return { way: way, title: words.title, value: said[way].value, items: said[way].can.map(v => ({ text: words[v] ?? v, value: v })) };
        });
    }

    function keepChoices(name: string, choices: var): void {
        root.choices = Object.assign({}, root.choices, { [name]: choices });
    }

    function askChoices(name: string): void {
        if (name !== "")
            account.call(["choices", name], said => root.keepChoices(name, said.choices ?? {}), null);
    }

    function choose(name: string, way: string, value: string): void {
        root.error = "";
        account.call(["choose", name, way, value], said => {
            root.error = said.ok ? "" : said.error;
            root.keepChoices(name, said.choices ?? {});
            if (!said.ok)
                root.askChoices(name);
        }, null);
    }

    function watch(on: bool): void {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on)
            root.refresh();
    }

    function take(said: var): void {
        root.state = said.state;
        const printers = said.printers.map(p => Object.assign(p, { reason: root.reasons[p.reason] ?? "" }));
        if (JSON.stringify(printers) !== JSON.stringify(root.printers))
            root.printers = printers;
        root.tellStops();
    }

    function refresh(): void {
        helper.call(["list"], said => {
            if (!said.ok) {
                root.error = said.error;
                return;
            }
            root.take(said);
            if (said.state === "on" && !root.held)
                root.hold();
        }, null);
    }

    function hold(): void {
        helper.call(["hold"], said => {
            if (!said.held)
                return;
            root.held = true;
            root.take(said);
        }, null);
    }

    function tellStops(): void {
        const stuck = root.printers.filter(p => p.blocked && p.jobs.some(j => j.mine));
        const now = stuck.reduce((all, p) => Object.assign(all, { [p.name]: p.reason }), {});
        const before = root.told;
        root.told = now;
        Object.keys(before).filter(name => before[name] !== now[name]).forEach(name => notices.takeBack(name));
        stuck.filter(p => before[p.name] !== p.reason).forEach(p => root.tellStop(p));
    }

    function tellStop(printer: var): void {
        const job = printer.jobs.find(j => j.mine).id;
        const goOn = printer.status === "stopped" ? [["resume", Tr.tr("Go on")]] : [];
        notices.tell(Tr.tr("%1 does not print").arg(printer.title), printer.reason, "printer", {
            about: printer.name,
            options: ["-t", "0"],
            buttons: [["default", Tr.tr("Open the queue")], ...goOn, ["queue", Tr.tr("Open the queue")], ["cancel", Tr.tr("Cancel printing")]],
            pressed: what => {
                if (what === "resume")
                    root.change(["resume", printer.name], error => notices.tell(Tr.tr("%1 does not go on").arg(printer.title), error, "dialog-warning"));
                else if (what === "cancel")
                    root.change(["cancel", job], error => notices.tell(Tr.tr("This could not be cancelled"), error, "dialog-warning"));
                else
                    root.openQueue();
            }
        });
    }

    function find(): void {
        root.found = [];
        root.searchedIn = root.security?.state.asked ?? "";
        helper.call(["find"], said => {
            root.error = said.ok ? "" : said.error;
            root.found = said.found ?? [];
            root.place = said.place ?? "";
            if (root.place === "unknown")
                root.searchedIn = said.asked ?? "";
        }, null);
    }

    function callHome(): void {
        root.error = "";
        if (root.place === "public") {
            if (root.searchedIn === "")
                root.find();
            else
                root.security.trust(true, root.searchedIn, said => {
                    if (said.ok)
                        root.find();
                    else
                        root.error = root.security.error;
                });
            return;
        }
        helper.call(["home", root.searchedIn], said => {
            if (said.ok)
                root.find();
            else
                root.error = said.error;
        }, null);
    }

    function change(args: var, failed = null, done = null, by = helper): void {
        root.error = "";
        by.call(args, said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok)
                done?.(said);
            else
                failed?.(said.error);
            root.refresh();
        }, null);
    }

    function turnOn(): void {
        root.change(["on"]);
    }

    // uri: an address such as 192.168.1.20 is enough
    function add(name: string, uri: string): void {
        const before = root.found;
        root.found = before.filter(one => one.uri !== uri);
        root.change(["add", name, uri], () => root.found = before, said => account.call(["region", said.name], null, null));
    }

    function remove(name: string): void {
        root.change(["remove", name]);
    }

    function setDefault(name: string): void {
        root.change(["default", name], null, null, account);
    }

    function cancel(job: string): void {
        root.change(["cancel", job]);
    }

    function resume(name: string): void {
        root.change(["resume", name]);
    }

    function testPage(name: string): void {
        root.change(["test", name]);
    }

    HelperProcess {
        id: helper

        script: "printers.py"
    }

    HelperProcess {
        id: account

        script: "printers.py"
    }

    Notices {
        id: notices

        app: Tr.tr("Printers")
    }

    onPrintersChanged: {
        if (root.printers.length > 0 && !root.held)
            root.hold();
    }

    FileView {
        id: notifierOfCups

        path: "/usr/lib/cups/notifier/dbus"
        printErrors: false
        onLoaded: root.hold()
    }

    BusWatch {
        enabled: root.held
        matches: ["PrinterStateChanged", "PrinterStopped", "PrinterAdded", "PrinterDeleted", "PrinterModified", "JobCreated", "JobState", "JobStopped", "JobCompleted"].map(member => `org.cups.cupsd.Notifier ${member}`)
        onReceived: root.refresh()
    }

    Timer {
        id: renewalOrWhileCupsTellsNothing

        interval: root.held ? 24 * 3600 * 1000 : 4000
        repeat: true
        running: root.held || root.watchers > 0 && root.state === "on"
        onTriggered: root.held ? root.hold() : root.refresh()
    }
}
