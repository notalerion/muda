// SPDX-License-Identifier: GPL-3.0-or-later
// Says that a program with a window fell. Two things must come together: hypr/hyprland/fallen.lua saw the window go
// after its program, and the journal has a line of systemd-coredump, which is looked for from then on and a little back. Nothing of it is kept or sent.
// New: looked at KDE's drkonqi, which needs a service of the system, and at devices.qml, which hears the journal the same way.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import qs.pieces
import qs.services

Scope {
    id: root

    property var apps: null
    property var session: null

    readonly property int longestDump: 5 * 60 * 1000 // RuntimeMaxSec of systemd-coredump@.service
    readonly property int shortTime: 10 * 60 * 1000
    readonly property int most: 20
    readonly property list<string> startThemselvesAgain: ["qs", "quickshell"]

    // { pid, kind, at } that wait for their dump, and { pid, exe } of the dumps read for them
    property var windows: []
    property var dumps: []
    // { program: { count, at } }
    property var falls: ({})

    function fresh(list: var): var {
        return list.filter(e => Date.now() - e.at < root.longestDump).slice(-root.most);
    }

    function windowWent(pid: string, kind: string): void {
        root.windows = root.fresh([...root.windows, { pid, kind, at: Date.now() }]);
        root.compare(pid);
        root.listen();
    }

    function listen(): void {
        if (root.windows.length === 0 || journal.running)
            return;
        root.dumps = [];
        journal.running = true;
    }

    function dumped(line: string): void {
        const said = Json.read(line, null, "journal");
        if (!said)
            return;
        const pid = String(said.COREDUMP_PID ?? "");
        root.dumps = [...root.dumps, { pid, exe: String(said.COREDUMP_EXE ?? "") }].slice(-root.most);
        root.compare(pid);
    }

    function compare(pid: string): void {
        const window = root.fresh(root.windows).find(w => w.pid === pid);
        const dump = root.dumps.find(d => d.pid === pid);
        if (!window || !dump)
            return;
        root.windows = root.windows.filter(w => w.pid !== pid);
        root.dumps = root.dumps.filter(d => d.pid !== pid);
        const entry = root.apps?.entryOf(window.kind);
        if (entry && Leaving.state === "" && !root.startThemselvesAgain.includes(dump.exe.split("/").pop()))
            root.fell({ id: entry.id, name: root.apps.identity(entry.id).name || entry.name, icon: entry.icon || "dialog-error" });
    }

    function fell(program: var): void {
        const before = root.falls[program.id];
        const count = before && Date.now() - before.at < root.shortTime ? before.count + 1 : 1;
        root.falls = Object.assign({}, root.falls, { [program.id]: { count, at: Date.now() } });
        if (count === 1)
            root.tell(program, Tr.tr("%1 closed by itself because of a fault").arg(program.name), Tr.tr("What was not saved may be lost."), []);
        else if (count === 2)
            data.call(["look", program.id], said => root.tellAgain(program, said.ok === true && said.why === ""));
    }

    function tellAgain(program: var, canBeginAnew: bool): void {
        const anew = Tr.tr("If its settings are the cause, it can begin anew. They are put aside and can be brought back for 30 days.");
        root.tell(program, Tr.tr("%1 closed by itself again").arg(program.name), canBeginAnew ? anew : Tr.tr("What was not saved may be lost."), canBeginAnew ? [["anew", Tr.tr("Begin anew")]] : []);
    }

    function tell(program: var, title: string, text: string, more: var): void {
        notices.tell(title, text, program.icon, {
            quietable: true,
            buttons: [["again", Tr.tr("Open again")], ...more],
            pressed: key => key === "anew" ? root.session.openProgram(program.id) : root.apps.launch(program.id)
        });
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            const told = event.name === "custom" ? /^muda-shell>>fell>>(\d+),(.*)$/.exec(String(event.data)) : null;
            if (told)
                root.windowWent(told[1], told[2]);
        }
    }

    Process {
        id: journal

        command: ["setpriv", "--pdeathsig", "TERM", "timeout", String(root.longestDump / 1000), "journalctl", "--quiet", "--follow", `--since=-${root.longestDump / 1000}s`, `--lines=${root.most}`, "--output=json", "--output-fields=COREDUMP_PID,COREDUMP_EXE", "MESSAGE_ID=fc2e22bc6ee647b6b90729ab34a250b1"]
        stdout: SplitParser {
            onRead: line => root.dumped(line)
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            const timeIsUp = code === 124;
            root.windows = timeIsUp ? root.fresh(root.windows) : [];
            Qt.callLater(root.listen);
        }
    }

    HelperProcess {
        id: data

        script: "programdata.py"
        limit: 10
    }

    Notices {
        id: notices

        app: Tr.tr("Programs")
    }
}
