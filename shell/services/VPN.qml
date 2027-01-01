pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.services

Singleton {
    id: root

    // state: disconnected, connecting, connected, needs-auth, error
    property var status: root.said("disconnected")
    readonly property bool connected: root.status.state === "connected"
    // What was asked for and no status has answered yet: "connect", "disconnect" or ""
    property string asked: ""
    readonly property bool connecting: connectProc.running || root.asked === "connect"
    readonly property bool disconnecting: disconnectProc.running || root.asked === "disconnect"
    property int pingMs: -1
    // It was connected, and nobody has switched it off or chosen another one since
    property bool stood: false
    property bool letGo: false
    readonly property bool dropped: root.stood && !root.letGo && !["connected", "error"].includes(root.status.state)

    property bool statusAgain: false
    // The next one, by id, while the one before still goes down
    property string pendingSwitchProvider: ""
    property bool autoConnectPending: false

    readonly property var config: GlobalConfig.utilities.vpn
    readonly property var providers: root.config.provider.values
    // By id, so a new name does not lose the choice; empty: none
    readonly property string selectedProvider: root.config.selectedProvider
    readonly property var selected: root.providers.find(p => p.id === root.selectedProvider) ?? null

    // What Muda knows of a program by itself; a new one is one entry. Commands, and `display`, may depend on the interface.
    // Whatever is left out: `NAME up`, `NAME down`, and connected while the interface is there
    readonly property var known: ({
            wireguard: {
                display: iface => iface,
                accepts: iface => /^[A-Za-z0-9_=+.][A-Za-z0-9_=+.-]{0,14}$/.test(iface),
                connectCmd: iface => ["pkexec", "wg-quick", "up", iface],
                disconnectCmd: iface => ["pkexec", "wg-quick", "down", iface],
                endsOnlyByHand: true,
                // TRANSLATORS: %1 = a shell command, leave it untranslated
                connectHint: error => root.hasAny(error, ["Unknown device type", "Protocol not supported"]) ? Tr.mark("WireGuard module not loaded. Run: %1", ["sudo modprobe wireguard"]) : ""
            },
            warp: {
                display: "Warp",
                iface: "CloudflareWARP",
                service: "warp-svc",
                connectCmd: ["warp-cli", "connect"],
                disconnectCmd: ["warp-cli", "disconnect"],
                statusCmd: ["warp-cli", "status"],
                parse: root.parseWarp,
                registerCmd: ["warp-cli", "registration", "new"]
            },
            netbird: {
                display: "NetBird",
                iface: "wt0",
                service: "netbird",
                connectCmd: ["netbird", "up", "--no-browser"],
                statusCmd: ["netbird", "status", "--json"],
                parse: root.parseNetBird
            },
            tailscale: {
                display: "Tailscale",
                iface: "tailscale0",
                service: "tailscaled",
                statusCmd: ["tailscale", "status", "--json"],
                parse: root.parseTailscale,
                // TRANSLATORS: %1 = a shell command, leave it untranslated
                connectHint: error => root.hasAny(error, ["Access denied", "checkprefs access denied"]) ? Tr.mark("Permission denied. Run in terminal: %1", ["sudo tailscale set --operator=$USER"]) : ""
            }
        })

    // The chosen provider: what the user wrote, then what Muda knows, then what most programs do
    readonly property var active: {
        const own = root.selected;
        const name = own ? own.name || "custom" : "wireguard";
        const known = root.known[name] ?? ({ iface: name, service: `${name}d` });
        const iface = own?.interface || known.iface || "";
        const here = value => typeof value === "function" ? value(iface) : value;
        const command = (key, usual) => own?.[key].length > 0 ? own[key] : here(known[key]) ?? [name, usual];
        return {
            displayName: own?.displayName || here(known.display) || name,
            interface: iface,
            accepted: known.accepts?.(iface) ?? true,
            connectCmd: command("connectCmd", "up"),
            disconnectCmd: command("disconnectCmd", "down"),
            statusCmd: known.statusCmd ?? ["ip", "link", "show"],
            parse: known.parse ?? (output => (iface !== "" && output.includes(`${iface}:`) ? root.said("connected") : root.gone(known.endsOnlyByHand ?? false))),
            service: known.service ?? "",
            connectHint: known.connectHint ?? (() => ""),
            registerCmd: known.registerCmd ?? null
        };
    }

    readonly property list<string> optionalKeys: ["displayName", "interface", "connectCmd", "disconnectCmd"]

    function said(state: string, reason = "", authUrl = ""): var {
        return { state, reason, authUrl };
    }

    // Not connected; byHand: its program says that somebody switched it off
    function gone(byHand: bool): var {
        return Object.assign(root.said("disconnected"), { byHand });
    }

    function hasAny(text: string, words: list<string>): bool {
        return words.some(w => text.includes(w));
    }

    function generateId(): string {
        return `vpn-${Date.now().toString(36)}-${Math.floor(Math.random() * 0x1000000).toString(36)}`;
    }

    // data: { name, displayName, interface, connectCmd[], disconnectCmd[] }
    function addProvider(data: var): void {
        const entry = { id: root.generateId(), name: data.name };
        for (const key of root.optionalKeys.filter(k => data[k].length > 0))
            entry[key] = data[key];
        root.config.provider.insert(entry);
    }

    function updateProvider(index: int, data: var): void {
        const provider = root.config.provider.at(index);
        if (!provider)
            return;
        root.ensureIds();
        provider.name = data.name;
        for (const key of root.optionalKeys) {
            if (data[key].length > 0)
                provider[key] = data[key];
            else
                provider.resetOption(key);
        }
    }

    function deleteProvider(index: int): void {
        root.config.provider.remove(index);
    }

    // What is connected goes down first, then the new one comes up
    function setActiveProvider(index: int): void {
        const id = root.config.provider.at(index)?.id ?? "";
        if (id === "")
            return;
        if (root.connected) {
            root.pendingSwitchProvider = id;
            root.disconnect();
        } else {
            root.config.selectedProvider = id;
        }
    }

    function ensureIds(): void {
        for (const provider of root.providers.filter(p => p.id === ""))
            provider.id = root.generateId();
    }

    // While there is any provider, one is chosen
    function ensureSelection(): void {
        if (!root.providers.some(p => p.id === root.selectedProvider))
            root.config.selectedProvider = root.providers[0]?.id ?? "";
    }

    function register(): void {
        if (root.status.state === "needs-auth" && root.active.registerCmd && !registerProc.running)
            registerProc.exec(root.active.registerCmd);
    }

    function connect(): void {
        root.stood = false;
        root.register();
        if (!root.active.accepted) {
            root.connectFailed(Tr.tr("The interface is a name of up to 15 letters and digits, not a path."));
        } else if (root.status.state === "needs-auth" && root.status.authUrl) {
            root.tell("needs-auth");
        } else if (!root.connected && !root.connecting) {
            root.asked = "connect";
            connectProc.exec(root.active.connectCmd);
        }
    }

    function disconnect(): void {
        if (root.active.accepted && root.connected && !root.connecting) {
            root.asked = "disconnect";
            root.letGo = true;
            disconnectProc.exec(root.active.disconnectCmd);
        }
    }

    function toggle(): void {
        root.connected ? root.disconnect() : root.connect();
    }

    function toast(title: string, text: string, icon: string, kind = Toast.Info): void {
        if (GlobalConfig.utilities.toasts.vpnChanged)
            Toaster.toast(title, text, icon, kind);
    }

    // A switch that was pressed stands on its new side, though nothing changed: the signal puts it back
    function failed(title: string, reason: string): void {
        root.asked = "";
        root.letGo = false;
        root.pendingSwitchProvider = "";
        root.connectedChanged();
        root.toast(title, reason, "vpn_key_alert", Toast.Warning);
    }

    function missing(): string {
        return Tr.tr("Could not start %1. Is it installed?").arg(root.active.displayName);
    }

    function connectFailed(reason: string): void {
        if (["connecting", "connected"].includes(root.status.state))
            root.status = root.said("disconnected");
        root.failed(Tr.tr("VPN connection failed"), reason);
    }

    function checkStatus(): void {
        root.statusAgain = statusProc.running;
        if (root.selectedProvider !== "")
            statusProc.running = true;
    }

    // Through the tunnel, or it would measure the way beside it
    function refreshStats(): void {
        if (root.connected && root.active.interface !== "" && !pingProc.running)
            pingProc.exec(["sh", "-c", 'ping -c1 -W2 -I "$1" 1.1.1.1 2>/dev/null || ping -c1 -W2 1.1.1.1 2>/dev/null', "sh", root.active.interface]);
    }

    function parseTailscale(output: string): var {
        const data = Json.read(output, null);
        if (!data) {
            const broken = root.hasAny(output, ["error", "Error", "failed"]) && !root.hasAny(output, ["Logged out", "Stopped", "not running"]);
            return root.said("disconnected", broken ? Tr.mark("Tailscale may not be running") : "");
        }
        switch (data.BackendState) {
        case "Running":
            return root.said("connected");
        case "Starting":
            return root.said("connecting");
        case "NeedsLogin":
            return root.said("needs-auth", Tr.mark("Login required"), data.AuthURL);
        case "NeedsMachineAuth":
            return root.said("needs-auth", Tr.mark("Machine authorisation required"), data.AuthURL);
        }
        return root.gone(data.BackendState === "Stopped");
    }

    function parseNetBird(output: string): var {
        if (output.trim() === "")
            return root.said("disconnected");
        const data = Json.read(output, null);
        if (!data)
            return root.said("error", Tr.mark("Failed to parse status"));
        if (data.management?.connected && data.signal?.connected)
            return root.said("connected");
        if (data.daemonStatus === "Idle")
            return root.gone(true);
        const error = data.management?.error ?? "";
        return root.hasAny(error, ["auth", "login"]) ? root.said("needs-auth", Tr.mark("Authentication required")) : root.said("disconnected", error);
    }

    // "Disconnected" before "Connected": some versions write them inside longer lines
    function parseWarp(output: string): var {
        if (root.hasAny(output, ["Registration Missing", "registration", "register", "Unable to connect"]))
            return root.said("needs-auth", Tr.mark("WARP registration required"));
        if (output.includes("Manual Disconnection"))
            return root.gone(true);
        const state = ["Disconnected", "Connecting", "Connected"].find(s => output.includes(s));
        return state ? root.said(state.toLowerCase()) : root.said("error", Tr.mark("Unknown WARP status"));
    }

    function askedToSignIn(text: string): bool {
        const url = text.match(/https?:\/\/\S+/);
        if (url)
            root.updateStatus(root.said("needs-auth", Tr.mark("Authentication required"), url[0]));
        return url !== null;
    }

    function updateStatus(next: var): void {
        const before = root.status;
        const cameBack = root.dropped && next.state === "connected";
        if (next.state === "needs-auth" && !next.authUrl)
            next.authUrl = before.authUrl;
        if (next.state === "connected") {
            root.stood = true;
            root.letGo = root.letGo && before.state === "connected";
        } else if (next.byHand || root.letGo) {
            root.stood = false;
        }
        if (["state", "reason", "authUrl"].some(k => next[k] !== before[k]))
            root.status = next;
        root.asked = "";
        if (next.state !== before.state && (next.state !== "error" || before.state !== "disconnected") && !root.dropped && !cameBack)
            root.tell(next.state);
        if (root.autoConnectPending) {
            root.autoConnectPending = false;
            root.connect();
        }
    }

    function tell(state: string): void {
        const name = root.active.displayName;
        const why = usual => Tr.trCtx("%1: %2", "vpn name and reason").arg(name).arg(root.status.reason ? Tr.trMarked(root.status.reason) : usual);
        switch (state) {
        case "connected":
            return root.toast(Tr.tr("VPN connected"), Tr.tr("Connected to %1").arg(name), "vpn_key");
        case "disconnected":
            return root.toast(Tr.tr("VPN disconnected"), Tr.tr("Disconnected from %1").arg(name), "vpn_key_off");
        case "needs-auth":
            return root.toast(Tr.tr("VPN authentication required"), why(Tr.tr("Authentication required")), "vpn_lock", Toast.Warning);
        case "error":
            return root.toast(Tr.tr("VPN error"), why(Tr.tr("Unknown error")), "error", Toast.Warning);
        }
    }

    onConnectedChanged: {
        if (!root.connected)
            root.pingMs = -1;
        const next = root.pendingSwitchProvider;
        if (next === "") {
            if (root.config.enabled !== root.connected)
                root.config.enabled = root.connected;
        } else if (!root.connected) {
            root.pendingSwitchProvider = "";
            Qt.callLater(() => {
                root.config.selectedProvider = next;
                root.connect();
            });
        }
    }

    onStatusChanged: root.register()

    onProvidersChanged: root.ensureSelection()

    onSelectedProviderChanged: {
        root.stood = false;
        root.letGo = false;
        root.status = root.said("disconnected");
        root.asked = "";
        Qt.callLater(root.checkStatus);
    }

    Component.onCompleted: {
        root.ensureIds();
        root.ensureSelection();
        if (root.selectedProvider !== "") {
            root.autoConnectPending = root.config.enabled;
            Qt.callLater(root.checkStatus);
        }
    }

    Connections {
        target: root.selectedProvider !== "" ? Nmcli : null

        function onDeviceInfoChanged(): void {
            Qt.callLater(root.checkStatus);
        }
        function onIsConnectedChanged(): void {
            Qt.callLater(root.checkStatus);
        }
    }

    Process {
        id: statusProc

        command: root.active.statusCmd
        onRunningChanged: {
            if (!running && root.statusAgain)
                Qt.callLater(root.checkStatus);
        }
        // qmllint disable incompatible-type
        environment: ({
                // qmllint enable incompatible-type
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8",
                LANGUAGE: "C.UTF-8"
            })
        stdout: StdioCollector {
            onStreamFinished: root.updateStatus(root.active.parse(text))
        }
        stderr: StdioCollector {
            onStreamFinished: {
                // TRANSLATORS: %1 = a shell command, leave it untranslated
                if (root.active.service && root.hasAny(text, ["doesn't appear to be running", "failed to connect", "not running"]))
                    root.updateStatus(root.said("disconnected", Tr.mark("Service not running (run: %1)", [`sudo systemctl start ${root.active.service}`])));
            }
        }
    }

    component Command: Process {
        id: command

        property bool ended: false

        signal neverStarted

        onRunningChanged: {
            if (command.running)
                command.ended = false;
            else if (!command.ended)
                command.neverStarted();
        }
        onExited: command.ended = true
    }

    Command {
        id: connectProc

        onNeverStarted: root.connectFailed(root.missing())
        onExited: code => Qt.callLater(() => {
            if (root.status.state === "needs-auth")
                return;
            if (code === 0)
                return root.checkStatus();
            console.warn(lc, `'${connectProc.command.join(" ")}' failed with exit code`, code);
            root.connectFailed(Tr.tr("Could not connect to %1").arg(root.active.displayName));
        })
        stdout: SplitParser {
            onRead: line => root.askedToSignIn(line)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const hint = root.active.connectHint(text);
                if (hint)
                    root.updateStatus(root.said("disconnected", hint));
                else if (!root.askedToSignIn(text) && text.includes("already exists"))
                    root.updateStatus(root.said("connected"));
            }
        }
    }

    Command {
        id: disconnectProc

        onNeverStarted: root.failed(Tr.tr("VPN disconnection failed"), root.missing())
        onExited: code => {
            // Still connected: the other one is not to start at some later end
            if (code !== 0)
                root.pendingSwitchProvider = "";
            root.letGo = root.letGo && code === 0;
            Qt.callLater(root.checkStatus);
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "" && !text.includes("[#]"))
                    console.warn(lc, "Disconnection error:", text.trim());
            }
        }
    }

    Process {
        id: registerProc

        onExited: code => {
            if (code === 0)
                Qt.callLater(root.checkStatus);
        }
    }

    Process {
        id: pingProc

        stdout: StdioCollector {
            onStreamFinished: root.pingMs = Math.round(parseFloat(text.match(/time[=<]\s*([\d.]+)\s*ms/i)?.[1] ?? "-1"))
        }
    }

    // warp-cli and tailscale come back before the tunnel stands, and tell nobody when it does
    // Without a network they stay at it for hours
    Timer {
        property int looks: 0

        interval: looks < 30 ? 1000 : 15000
        repeat: true
        running: root.status.state === "connecting"
        onRunningChanged: looks = 0
        onTriggered: {
            looks += 1;
            root.checkStatus();
        }
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.vpn"
        defaultLogLevel: LoggingCategory.Info
    }
}
