import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "ui"

// The window of the installer in the live system: joins Main.qml, which only shows and asks, with muda-install, which runs as
// root and does it, and with the network. The passwords go to the standard input of muda-install and nowhere else.
Item {
    id: root

    // Where the USB lies; the image has its sum beside it
    property string image: "/run/archiso/bootmnt/muda/x86_64/airootfs.sfs"
    readonly property var tool: ["sudo", "-n", "/usr/lib/muda/current/os/installer/muda-install"]
    readonly property var device: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    // Taken at the start of "run"
    property bool working

    component Tool: Process {
        id: tool

        property var program: root.tool
        // One line for its standard input
        property string send
        property var then: null
        property var next: null

        // A question that comes while it runs waits; only the last one counts
        function start(args: var, line: string, then: var): void {
            if (running) {
                next = [args, line, then];
                return;
            }
            tool.command = [...tool.program, ...args];
            tool.send = line;
            tool.then = then;
            tool.stdinEnabled = true;
            tool.running = true;
        }

        onStarted: {
            if (send)
                write(send + "\n");
            send = "";
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            id: out
        }
        onExited: {
            let told;
            try {
                told = JSON.parse(out.text);
            } catch (e) {
                told = { ok: false, why: "The installer does not answer. Restart the PC and try again" };
            }
            const then = tool.then, next = tool.next;
            tool.next = null;
            then(told);
            if (next)
                Qt.callLater(() => tool.start(...next));
        }
    }

    function read(): void {
        if (!root.working)
            disks.start(["disks"], "", told => Array.isArray(told) ? app.seen(told) : app.blind = told.why);
    }

    Tool { id: disks }
    Tool { id: steps }
    Tool { id: room }
    Tool { id: check }
    Tool { id: key }
    Tool { id: hardware }
    Tool { id: log }
    Tool { id: alone; program: ["python3", "-B", Qt.resolvedUrl("../../modules/diagnostics/reports.py").toString().replace("file://", "")] }
    Tool { id: computer; program: ["python3", "-B", Qt.resolvedUrl("../../modules/diagnostics/computer.py").toString().replace("file://", "")] }

    function gather(): void {
        app.report = "";
        const disks = [...app.disks, ...app.now].reduce((all, d) => all.concat(d.serial, d.partitions.map(p => p.label)), []);
        const names = [app.name, app.wifi, app.timezone, ...app.networks.map(n => n.name), ...disks];
        log.start(["log"], "", told => { root.tellByItself(told.fault ?? { step: "unknown" }); computer.start(["fault"], JSON.stringify({ log: told.log ?? "", names }), made => {
            app.report = made.text ?? "";
            app.reportSaid = made.text ? "" : T.tr(made.error ?? made.why);
        }); });
    }

    function tellByItself(fault: var): void {
        if (app.reports)
            alone.start(["failed"], JSON.stringify(fault), said => app.told = said.id ? said : null);
    }

    readonly property bool reachable: Networking.connectivity === NetworkConnectivity.Full
    onReachableChanged: root.sendWaiting()

    function sendWaiting(): void {
        if (root.reachable && app.reports && app.told && !app.told.sent)
            alone.start(["go"], "", said => {
                const gone = (said.sent ?? []).find(r => r.id === app.told?.id);
                if (gone)
                    app.told = { id: gone.id, sent: true, body: gone.body };
            });
    }

    Process {
        id: run

        property string send
        property bool ended

        stdinEnabled: true
        onStarted: {
            write(send + "\n");
            send = "";
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                let event;
                try {
                    event = JSON.parse(line);
                } catch (e) {
                    return;
                }
                run.ended = run.ended || event.event === "done" || event.event === "error";
                app.tell(event);
            }
        }
        onExited: {
            root.working = false;
            if (!run.ended)
                app.tell({ event: "error", text: "The installer stopped in the middle", changed: true, changes: "It is not known what was changed. The disks are read again when you try again" });
            root.read();
        }
    }

    Component.onCompleted: {
        root.read();
        alone.start(["read"], "", told => app.reports = told.send === true);
        computer.start(["list"], "", () => {});
        key.start(["key"], "", told => app.recovery = told.key ?? "");
        hardware.start(["hardware"], "", told => app.pc = told.name ? told : null);
    }

    // Back from another window, such as the terminal
    readonly property bool active: Window.active
    onActiveChanged: if (active) root.read()

    Main {
        id: app

        anchors.fill: parent
        focus: true

        onAsk: question => steps.start(["steps", "-"], JSON.stringify(question), told => app.reply(told))
        onGauge: (serial, part) => room.start(["room", serial, part], "", told => app.measured(told.why === undefined ? { min: 0, max: 0, why: "It cannot be measured" } : told.ok === false ? { min: 0, max: 0, why: told.why } : told))
        onVerify: check.start(["check", "-"], JSON.stringify(app.order()), told => app.verdict = told)
        onRefresh: root.read()
        onRetry: root.read()
        onInstall: {
            root.working = true;
            alone.start(["switch", app.reports ? "on" : "off"], "", () => {});
            run.ended = false;
            run.command = [...root.tool, "run", "-", "--image", root.image];
            // The first line is the plan, the second one the passwords
            run.send = JSON.stringify(Object.assign(app.order(), app.risky ? { copy: app.copied } : {})) + "\n" + JSON.stringify(app.secrets());
            run.stdinEnabled = true;
            run.running = true;
        }
        onTerminal: helper.open(["muda-live-terminal"])
        onGparted: helper.open(["sudo", "-n", "/usr/bin/gparted"])
        onRestart: Quickshell.execDetached(["systemctl", "reboot"])
        onLeave: Qt.quit()
        onKeyboardChanged: root.type()
        onJoin: (name, password) => root.join(name, password)
        onAtChanged: {
            if (app.at === "network")
                slow.restart();
            else if (app.at === "fault")
                root.gather();
        }
        onTestComputer: helper.open(["env", `MUDA_LANG=${T.lang}`, "qs", "-p", "/usr/local/lib/muda-check"])
        onFindSticks: computer.start(["sticks"], "", told => app.sticks = told.sticks ?? [])
        onSaveReport: where => computer.start(["save", where, "fault"], "", told => app.reportSaid = told.ok ? T.tr("Saved: %1", told.path) : T.tr(told.error ?? told.why))
        onSendReport: computer.start(["send", "fault"], "", told => app.reportSaid = told.ok ? T.tr("Sent. Its number is %1", told.id) : T.tr("It was not sent: %1", T.tr(told.error ?? told.why)))
    }
    // The disks can be others afterwards
    Process {
        id: helper

        function open(command: var): void {
            if (running)
                return;
            helper.command = command;
            helper.running = true;
        }

        onExited: root.read()
    }

    // The chosen keyboard counts at once: the passwords are typed with it
    function type(): void {
        const [layout, variant] = app.keyboard.split(":");
        if (/^[a-z]+$/.test(layout) && /^[A-Za-z0-9_-]*$/.test(variant ?? ""))
            Quickshell.execDetached(["hyprctl", "eval", `hl.config({ input = { kb_layout = "${layout}", kb_variant = "${variant ?? ""}" } })`]);
    }

    Tool {
        id: board

        program: ["hyprctl"]
    }
    Connections {
        target: T

        function onCapsAsked(): void {
            board.start(["-j", "devices"], "", told => T.caps = told.keyboards?.find(k => k.main)?.capsLock ?? false);
        }
    }

    // The network
    readonly property bool cable: Networking.devices.values.some(d => d.type === DeviceType.Wired && d.connected)
    // Those of offices and universities want more than a password: Settings can do that later
    readonly property var other: [WifiSecurityType.Wpa3SuiteB192, WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.DynamicWep, WifiSecurityType.Leap]
    readonly property var open: [WifiSecurityType.Open, WifiSecurityType.Owe]
    readonly property var around: [...(root.device?.networks.values ?? [])].filter(n => n.name && !root.other.includes(n.security)).sort((a, b) => b.connected - a.connected || b.signalStrength - a.signalStrength)

    Binding {
        target: app
        property: "net"
        value: root.cable ? "cable" : root.around.length ? "list" : slow.running && root.device ? "searching" : "none"
    }
    Binding {
        target: app
        property: "networks"
        value: root.around.map(n => ({ name: n.name, secured: !root.open.includes(n.security), text: `${root.open.includes(n.security) ? "Open" : "Secured"}, ${n.signalStrength > .6 ? "strong" : "weak"} signal` }))
    }
    Binding {
        target: root.device
        when: !!root.device
        property: "scannerEnabled"
        value: app.at === "network"
    }
    Timer {
        id: slow

        interval: 8000
    }

    property var joining: null

    function join(name: string, password: string): void {
        const network = root.around.find(n => n.name === name);
        if (!network)
            return app.joined("failed");
        root.joining = network;
        patience.restart();
        if (network.connected)
            root.reached();
        else if (password)
            network.connectWithPsk(password);
        else
            network.connect();
    }
    // Connected; perhaps to a page that wants a sign-in first
    function reached(): void {
        patience.stop();
        root.joining = null;
        Networking.checkConnectivity();
        portal.restart();
    }
    Connections {
        target: root.joining

        function onConnectedChanged(): void {
            if (root.joining?.connected)
                root.reached();
        }
        function onConnectionFailed(reason: int): void {
            const wrong = [ConnectionFailReason.NoSecrets, ConnectionFailReason.WifiAuthTimeout, ConnectionFailReason.WifiClientDisconnected, ConnectionFailReason.WifiClientFailed].includes(reason);
            // A wrong password would be tried again and again
            root.joining?.forget();
            root.joining = null;
            patience.stop();
            app.joined(wrong ? "wrong" : "failed");
        }
    }
    Timer {
        id: patience

        interval: 40000
        onTriggered: {
            root.joining = null;
            app.joined("failed");
        }
    }
    Timer {
        id: portal

        interval: 1500
        onTriggered: app.joined(Networking.connectivity === NetworkConnectivity.Portal ? "portal" : "online")
    }
}
