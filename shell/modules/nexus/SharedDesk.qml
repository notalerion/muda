// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.profiles.services
import qs.utils

// Settings > Shared desk: what is on, who is there, and the ways to change it. Every style's page
// shows this. The program behind it is a module of the role "shared-desk"; one at a time is on.
Singleton {
    id: root

    readonly property var programs: [
        { module: "twindesk", label: "TwinDesk", script: "twindesk/twindesk.py" },
        { module: "shared-input", label: "lan-mouse", script: "shared-input/shared_input.py" }
    ]
    property string module: "twindesk"
    readonly property bool twin: module === "twindesk"
    property var installed: []
    // The user chose in the list; until then this follows the one that is on, else TwinDesk,
    // whose page offers to build it
    property bool picked: false

    property bool built: true
    property bool old: false
    property bool access: true
    property bool given: false // its helper has that right, also while the desk is off
    property string wall: ""
    readonly property bool canOpenWall: wall === "shut"
    readonly property string wallText: ({
            "": "",
            shut: Tr.tr("The firewall keeps your other computers out."),
            home: Tr.tr("The firewall lets other computers in only at home. Is this your own network? Then mark it as home in Settings, Privacy & security.")
        })[wall] ?? Tr.tr("%1 is on here and may keep your other computers out. If they do not find each other, open the ports 47800 (TCP) and 47801 (UDP) in it, on each computer.").arg(wall)
    // "3/5 Compiling" while TwinDesk is being built, else ""
    property string buildStep: ""
    property real buildPart: 0
    readonly property bool building: buildProc.running
    property bool deskEnabled: false
    property bool pointerEnabled: true
    property bool clipboardEnabled: true
    property bool filesEnabled: true
    property bool phoneEnabled: false
    property string role: "both"
    property int clipboardMaxMb: 10
    property int fileMaxMb: 25
    property string fileReceiveDir: ""
    property string localFingerprint: ""
    // [{ fingerprint, label, connected, phone }], lan-mouse: [{ fingerprint, label, position }]
    property var peers: []
    // [{ id, name, me, connected, x, y, screens: [{ x, y, w, h, mm: { w, h } or null, size }] }] in one plane of pixels,
    // and where the pointer goes over: [{ id, side, at, from, to, open }]; not open: that computer is not there now
    property var computers: []
    property var ways: []
    readonly property bool arranging: moves > 0
    property string statusMessage: ""
    readonly property string trouble: [Tr.tr("Running"), Tr.tr("Stopped"), Tr.tr("TwinDesk is not built yet")].includes(statusMessage) ? "" : statusMessage
    readonly property var gone: twin && deskEnabled ? peers.filter(p => !p.connected) : []
    readonly property string mapText: computers.length > 1 ? "" : twin && !deskEnabled ? Tr.tr("Turn on shared desk to arrange your computers") : computers.length === 1 ? Tr.tr("No other computers yet") : old ? "" : Tr.tr("Waiting for TwinDesk")
    readonly property bool busy: changes > 0

    property int holders: 0
    property int changes: 0
    property int moves: 0

    // Call hold(true) while a page shows this
    function hold(on: bool): void {
        holders = Math.max(0, holders + (on ? 1 : -1));
        if (on) {
            built = true; // asked again: it may have been built meanwhile
            refreshStatus();
        } else if (holders === 0)
            picked = false;
    }

    function setting(key: string): var {
        return ({
                pointer: pointerEnabled,
                clipboard: clipboardEnabled,
                files: filesEnabled,
                phone: phoneEnabled
            })[key];
    }

    // Another program: the engine switches the one that is on off first, and back on if this fails
    function setProgram(name: string): void {
        if (name === module)
            return;
        const wasOn = deskEnabled;
        module = name;
        picked = true;
        peers = [];
        computers = [];
        ways = [];
        statusMessage = "";
        if (wasOn)
            setDeskEnabled(true);
        else
            refreshStatus();
    }

    function setSetting(key: string, value: var): void {
        change(engine, ["set-setting", module, key, JSON.stringify(value), "--json"]);
    }

    function setDeskEnabled(wantOn: bool): void {
        if (wantOn)
            change(engine, ["enable", module, "--consent", "--json"], root.fitWall);
        else
            change(engine, ["disable", module, "--json"], root.fitWall);
    }

    // Downloads and compiles TwinDesk, then switches it on
    function build(): void {
        if (building)
            return;
        statusMessage = "";
        buildStep = Tr.tr("Starting");
        buildPart = 0;
        buildProc.last = "";
        buildProc.running = true;
    }

    function stopBuild(): void {
        buildProc.stopped = true;
        buildProc.running = false;
    }

    function moveComputer(id: string, x: real, y: real): void {
        const it = computers.find(c => c.id === id);
        if (!it)
            return;
        const by = { x: Math.round(x) - it.x, y: Math.round(y) - it.y };
        computers = computers.map(c => c === it ? Object.assign({}, c, { x: c.x + by.x, y: c.y + by.y, screens: c.screens.map(s => Object.assign({}, s, { x: s.x + by.x, y: s.y + by.y })) }) : c);
        ways = [];
        const asked = module;
        moves++;
        change(program(), twin ? ["move", id, String(it.x + by.x), String(it.y + by.y)] : ["peer", "move", id, sideOf(it.x + by.x, it.y + by.y)], said => {
            if (said.computers && asked === root.module)
                root.readStatus(said);
        }, () => moves--);
    }

    function removeComputer(id: string): void {
        if (twin)
            change(program(), ["remove", id]);
    }

    // lan-mouse knows only sides: every computer is drawn as one usual screen around this one
    readonly property var usual: ({ w: 1920, h: 1080 })

    function sideOf(x: real, y: real): string {
        if (Math.abs(x / usual.w) >= Math.abs(y / usual.h))
            return x < 0 ? "left" : "right";
        return y < 0 ? "top" : "bottom";
    }

    function aroundMe(list: var): var {
        const steps = { left: [-1, 0], right: [1, 0], top: [0, -1], bottom: [0, 1] };
        const count = { left: 0, right: 0, top: 0, bottom: 0 };
        const one = (id, name, me, x, y) => ({ id, name, me, connected: undefined, x, y, screens: [{ x, y, w: usual.w, h: usual.h, mm: null, size: "" }] });
        return [one("", Tr.tr("This computer"), true, 0, 0), ...list.map(p => {
            const side = steps[p.position] ? p.position : "right";
            const far = ++count[side];
            return one(p.fingerprint, p.label || String(p.fingerprint).slice(0, 11), false, steps[side][0] * far * usual.w, steps[side][1] * far * usual.h);
        })];
    }

    function waysAround(list: var): var {
        const edges = { left: [0, usual.h], right: [usual.w, usual.h], top: [0, usual.w], bottom: [usual.h, usual.w] };
        return [...new Set(list.map(p => edges[p.position] ? p.position : "right"))].map(side => ({ id: "", side, at: edges[side][0], from: 0, to: edges[side][1], open: true }));
    }

    // TwinDesk's own window: pairing has no way in from outside
    function openWindow(): void {
        if (twin)
            change(program(), ["window"]);
    }

    function giveAccess(): void {
        if (twin)
            change(program(), ["access"]);
    }

    function takeAccess(): void {
        if (twin)
            change(program(), ["noaccess"]);
    }

    function fitWall(): void {
        change([`${Paths.modules}/security/security.py`], ["ports"]);
    }

    function refreshStatus(): void {
        runner.call([...engine, "list", "--json"], said => {
            if (Array.isArray(said.modules))
                root.readList(said.modules);
        });
        askStatus();
    }

    // Each answer belongs to the program it was asked of
    function askStatus(): void {
        const asked = module;
        runner.call([...program(), "status"], said => {
            if (asked === root.module)
                root.readStatus(said);
        });
    }

    function change(program: var, args: var, done: var, after: var): void {
        changes++;
        runner.call([...program, ...args], said => {
            changes--;
            after?.();
            if (said.ok)
                done?.(said);
            root.statusMessage = said.ok ? "" : String(said.error || said.message || root.statusMessage);
            root.refreshStatus();
        });
    }

    function program(): var {
        return ["-I", `${Paths.modules}/${programs.find(p => p.module === module).script}`];
    }

    readonly property var engine: [String(Quickshell.env("MUDA_MODULES_ENGINE") || "").trim() || Quickshell.shellPath("profiles/modules_engine.py")]

    function readList(modules: var): void {
        const desks = modules.filter(m => m && programs.some(p => p.module === m.name));
        const before = module;
        installed = desks.map(m => m.name);
        const on = desks.find(m => m.enabled);
        if (on && !picked)
            module = on.name;
        else if (!picked && !on && installed.includes("twindesk"))
            module = "twindesk";
        else if (!installed.includes(module) && desks.length > 0)
            module = desks[0].name;
        if (module !== before) {
            peers = [];
            askStatus();
        }
        const mod = desks.find(m => m.name === module);
        if (!mod)
            return;
        const vals = mod.values || {};
        deskEnabled = Boolean(mod.enabled);
        pointerEnabled = Boolean(vals.pointer ?? true);
        clipboardEnabled = Boolean(vals.clipboard ?? true);
        filesEnabled = Boolean(vals.files);
        phoneEnabled = Boolean(vals.phone);
        role = String(vals.role || "both");
        clipboardMaxMb = Number(vals.clipboard_max_mb || 10);
        fileMaxMb = Number(vals.file_max_mb || 25);
        fileReceiveDir = String(vals.file_receive_dir || "");
        if (mod.state === "broken" && mod.reason)
            statusMessage = String(mod.reason);
    }

    function readStatus(status: var): void {
        let list;
        if (twin) {
            built = Boolean(status.built);
            old = Boolean(status.old);
            access = status.access ?? true;
            given = Boolean(status.given);
            wall = status.wall ?? "";
            list = (status.devices ?? []).map(d => ({ fingerprint: d.id, label: d.name, connected: d.connected, phone: d.phone }));
            if (!built)
                statusMessage = Tr.tr("TwinDesk is not built yet");
            else
                statusMessage = String(status.problem || (status.running ? Tr.tr("Running") : Tr.tr("Stopped")));
        } else {
            localFingerprint = String(status.fingerprint || "");
            list = Array.isArray(status.peers) ? status.peers : [];
            old = false;
            if (["", Tr.tr("Running"), Tr.tr("Stopped")].includes(statusMessage))
                statusMessage = status.active ? Tr.tr("Running") : Tr.tr("Stopped");
        }
        const next = {
            peers: list,
            computers: twin ? status.computers ?? [] : aroundMe(list),
            ways: twin ? status.ways ?? [] : waysAround(list)
        };
        // Only a change: new tiles would jump under the hand. While one is moved, older answers do not count
        for (const key of arranging ? ["peers"] : Object.keys(next)) {
            if (JSON.stringify(next[key]) !== JSON.stringify(root[key]))
                root[key] = next[key];
        }
    }

    Process {
        id: buildProc

        property string last: ""
        property bool stopped: false

        // timeout hands the signal of stopBuild() on to the downloads and compilers
        command: ["timeout", "2h", `${Quickshell.env("MUDA_RELEASE") || Quickshell.shellPath("..")}/bin/muda`, "twindesk", "build"]
        stderr: SplitParser {
            onRead: line => {
                const step = /step (\d+)\/(\d+): (.*)/.exec(line);
                if (step) {
                    root.buildStep = step[3];
                    root.buildPart = Number(step[1]) / Number(step[2]);
                } else if (line.trim() !== "") {
                    buildProc.last = line.trim();
                }
            }
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            root.buildStep = "";
            if (code === 0) {
                root.built = true;
                root.setDeskEnabled(true);
            } else if (!stopped) {
                root.statusMessage = last || Tr.tr("TwinDesk could not be built");
            }
            stopped = false;
        }
    }

    HelperProcess {
        id: runner

        script: "python3"
        repeats: true
    }

    // Devices connect and pair in TwinDesk's own window, so look again while a page is open
    Timer {
        interval: 3000
        repeat: true
        running: root.twin && root.deskEnabled && root.holders > 0
        onTriggered: {
            if (!runner.busy)
                root.askStatus();
        }
    }
}
