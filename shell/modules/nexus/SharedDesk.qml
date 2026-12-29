// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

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
    // "3/5 Compiling" while TwinDesk is being built, else ""
    property string buildStep: ""
    property real buildPart: 0
    readonly property bool building: buildProc.running
    property bool deskEnabled: false
    property bool pointerEnabled: true
    property bool clipboardEnabled: true
    property bool filesEnabled: false
    property bool phoneEnabled: false
    property string role: "both"
    property int clipboardMaxMb: 10
    property int fileMaxMb: 25
    property string fileReceiveDir: ""
    property string localFingerprint: ""
    // [{ fingerprint, label, position, connected, phone }]; the last two only from TwinDesk
    property var peers: []
    property string statusMessage: ""
    readonly property bool busy: cliProc.running && !["list", "status"].includes(activeKind)

    property int holders: 0
    property var cmdQueue: []
    property string activeKind: ""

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
        statusMessage = "";
        if (wasOn)
            setDeskEnabled(true);
        else
            refreshStatus();
    }

    function setSetting(key: string, value: var): void {
        runEngine("set-setting", ["set-setting", module, key, JSON.stringify(value), "--json"]);
    }

    function setDeskEnabled(wantOn: bool): void {
        if (wantOn)
            runEngine("enable", ["enable", module, "--consent", "--json"]);
        else
            runEngine("disable", ["disable", module, "--json"]);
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

    function movePeer(fp: string, side: string): void {
        if (fp && side)
            runCli("move", twin ? ["place", fp, side] : ["peer", "move", fp, side]);
    }

    // TwinDesk's own window: pairing has no way in from outside
    function openWindow(): void {
        if (twin)
            runCli("window", ["window"]);
    }

    function refreshStatus(): void {
        runEngine("list", ["list", "--json"]);
        runCli("status", ["status"]);
    }

    function resolveCliPath(): string {
        const script = programs.find(p => p.module === module).script;
        const envDir = String(Quickshell.env("MUDA_MODULES_ROOT") || "").trim();
        if (envDir !== "")
            return `${envDir.replace(/\/+$/, "")}/${script}`;
        return Quickshell.shellPath(`../modules/${script}`);
    }

    function resolveEnginePath(): string {
        const envPath = String(Quickshell.env("MUDA_MODULES_ENGINE") || "").trim();
        return envPath !== "" ? envPath : Quickshell.shellPath("profiles/modules_engine.py");
    }

    function runCli(kind: string, args: var): void {
        enqueueProc(kind, ["python3", "-I", resolveCliPath()].concat(args));
    }

    function runEngine(kind: string, args: var): void {
        enqueueProc(kind, ["python3", resolveEnginePath()].concat(args));
    }

    // Each answer belongs to the program it was asked of
    function enqueueProc(kind: string, command: var): void {
        cmdQueue = [...cmdQueue, { kind: kind, command: command, module: module }];
        startNextCli();
    }

    function startNextCli(): void {
        if (cliProc.running || cmdQueue.length === 0)
            return;
        const job = cmdQueue[0];
        cmdQueue = cmdQueue.slice(1);
        activeKind = job.kind;
        cliProc.module = job.module;
        cliProc.outBuf = "";
        cliProc.errBuf = "";
        cliProc.command = job.command;
        cliProc.running = true;
    }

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
            runCli("status", ["status"]);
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
            list = (status.devices ?? []).map(d => ({ fingerprint: d.id, label: d.name, position: d.side || "right", connected: d.connected, phone: d.phone }));
            if (!built)
                statusMessage = Tr.tr("TwinDesk is not built yet");
            else
                statusMessage = String(status.problem || (status.running ? Tr.tr("Running") : Tr.tr("Stopped")));
        } else {
            localFingerprint = String(status.fingerprint || "");
            list = Array.isArray(status.peers) ? status.peers : [];
            if (["", Tr.tr("Running"), Tr.tr("Stopped")].includes(statusMessage))
                statusMessage = status.active ? Tr.tr("Running") : Tr.tr("Stopped");
        }
        // Only a change: new tiles would jump under the hand
        if (JSON.stringify(list) !== JSON.stringify(peers))
            peers = list;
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

    Process {
        id: cliProc

        property string module: ""
        property string outBuf: ""
        property string errBuf: ""

        stdout: SplitParser {
            splitMarker: ""
            onRead: data => cliProc.outBuf += data
        }

        stderr: SplitParser {
            splitMarker: ""
            onRead: data => cliProc.errBuf += data
        }

        onExited: code => { // qmllint disable signal-handler-parameters
            const kind = root.activeKind;
            root.activeKind = "";
            let parsed = null;
            try {
                parsed = JSON.parse(cliProc.outBuf.trim() || "{}");
            } catch (e) {}

            if (kind === "list" && Array.isArray(parsed?.modules)) {
                root.readList(parsed.modules);
            } else if (kind === "status" && parsed) {
                if (cliProc.module === root.module)
                    root.readStatus(parsed);
            } else if (parsed && kind !== "status") {
                if (parsed.ok === false && (parsed.error || parsed.message))
                    root.statusMessage = String(parsed.error || parsed.message);
                else if (parsed.ok === true)
                    root.statusMessage = "";
                root.refreshStatus();
            } else if (code !== 0) {
                root.statusMessage = cliProc.errBuf.trim() || Tr.tr("Command failed");
            }
            root.startNextCli();
        }
    }

    // Devices connect and pair in TwinDesk's own window, so look again while a page is open
    Timer {
        interval: 3000
        repeat: true
        running: root.twin && root.deskEnabled && root.holders > 0
        onTriggered: {
            if (!cliProc.running)
                root.runCli("status", ["status"]);
        }
    }
}
