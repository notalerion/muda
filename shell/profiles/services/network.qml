pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    // What carries the traffic: "ethernet", "wifi" or "" (nothing). Cable wins
    readonly property string link: {
        if (!Nmcli.isConnected)
            return "";
        return Nmcli.deviceInfo[Nmcli.activeInterface]?.type === "ethernet" ? "ethernet" : "wifi";
    }
    readonly property bool connected: root.link !== ""
    readonly property string type: root.link === "ethernet" ? "ethernet" : "wifi"
    // full, portal (a page wants a sign-in), limited, none, unknown (nobody checks)
    readonly property string internet: Nmcli.connectivity
    readonly property bool online: root.connected && (root.internet === "full" || root.internet === "unknown")
    readonly property string ssid: Nmcli.active?.ssid ?? ""
    // What a bar calls it, "" without a connection
    readonly property string name: !root.connected ? "" : root.link === "ethernet" ? Tr.tr("Ethernet") : root.ssid || Tr.tr("Wi-Fi")
    readonly property int strength: Nmcli.active?.strength ?? 0
    readonly property bool scanning: Nmcli.scanning

    readonly property bool running: Nmcli.serviceRunning
    readonly property bool wifiAvailable: root.cards.some(c => c.kind === "wifi")
    readonly property bool wifiEnabled: root.wifiProblem === ""
    // Why there is no list: service, adapter, switch, airplane, off or "" (there is one)
    readonly property string wifiProblem: {
        if (!root.running)
            return "service";
        if (!root.wifiAvailable)
            return "adapter";
        if (!Nmcli.wifiHardwareEnabled)
            return "switch";
        if (!Nmcli.wifiEnabled)
            return root.airplane ? "airplane" : "off";
        return "";
    }
    readonly property string wifiProblemText: ({
            service: Tr.tr("The network service is not running"),
            adapter: Tr.tr("No Wi-Fi adapter found"),
            switch: Tr.tr("Wi-Fi is switched off by a key or switch on this computer"),
            airplane: Tr.tr("Airplane mode is on"),
            off: Tr.tr("Wi-Fi is turned off")
        })[root.wifiProblem] ?? ""
    // The menu of the network picture: what is wrong, in one sentence
    function diagnose(): void {
        notices.tell(Tr.tr("Network"), root.wifiProblemText || root.internetText, "network-wireless");
    }

    readonly property string internetText: {
        if (!root.running)
            return Tr.tr("The network service is not running");
        if (!root.connected)
            return Tr.tr("Not connected");
        if (root.portal)
            return Tr.tr("Sign-in required");
        switch (root.internet) {
        case "limited":
        case "none":
            return Tr.tr("No internet access");
        case "full":
            return Tr.tr("Internet access");
        default:
            return Tr.tr("Connected");
        }
    }

    readonly property var withoutPassword: /^(--|OWE(-TM)?)?$/
    readonly property var networks: {
        const bySsid = new Map();
        for (const p of Nmcli.savedWifi) {
            if (!bySsid.has(p.ssid))
                bySsid.set(p.ssid, p);
        }
        return Nmcli.networks.map(n => {
            const profile = bySsid.get(n.ssid) ?? null;
            const security = String(n.security ?? "");
            const secured = !root.withoutPassword.test(security.trim());
            const enterprise = security.includes("802.1X");
            return {
                ssid: String(n.ssid ?? ""),
                bssid: String(n.bssid ?? ""),
                strength: Number(n.strength) || 0,
                active: Boolean(n.active),
                connecting: root.connectingSsid === n.ssid,
                security: security,
                frequency: Number(n.frequency) || 0,
                secured: secured,
                // connect() with "" would fail: ask for the password first
                needsKey: secured && !profile && !enterprise,
                // A user name is needed too: connect() opens the sign-in window
                enterprise: enterprise,
                band: n.frequency > 5925 ? "6 GHz" : n.frequency > 4900 ? "5 GHz" : "2.4 GHz",
                known: Boolean(profile),
                uuid: profile?.uuid ?? "",
                autoconnect: profile?.autoconnect ?? true
            };
        }).sort((a, b) => (Number(b.active) - Number(a.active)) || (Number(b.connecting) - Number(a.connecting)) || (Number(b.known) - Number(a.known)) || (b.strength - a.strength));
    }
    // Saved networks, near or not: { uuid, ssid, security, autoconnect, metered }
    readonly property var known: [...Nmcli.savedWifi].sort((a, b) => a.ssid.localeCompare(b.ssid))
    // Adapters: { id, kind (wifi or ethernet), connected, connecting, cable, speed (Mbit/s), uuid,
    // profile, autoconnect, metered, meteredChoice (yes, no or unknown), ip, subnet, prefix, gateway, dns, ipv6, mac }
    readonly property var cards: Object.keys(Nmcli.deviceInfo).map(id => {
        const d = Nmcli.deviceInfo[id];
        const profile = Nmcli.savedProfiles.find(p => p.uuid === d.uuid);
        return {
            id: id,
            kind: d.software ? "" : d.type,
            connected: d.state === 100,
            connecting: d.state >= 40 && d.state < 100,
            cable: d.cable,
            speed: d.speed,
            uuid: d.uuid,
            profile: d.connection,
            autoconnect: profile?.autoconnect ?? true,
            metered: d.metered,
            meteredChoice: String(profile?.metered ?? "unknown"),
            ip: d.ipAddress,
            subnet: d.subnet,
            prefix: d.prefix,
            gateway: d.gateway,
            dns: d.dns,
            ipv6: d.ipv6,
            mac: d.mac
        };
    }).filter(c => c.kind === "wifi" || c.kind === "ethernet")

    readonly property string connectingSsid: Nmcli.joiningSsid || Nmcli.connectingSsid()
    // The last try that failed: { id: the network or card, kind: see NetworkSignIn.describe, uuid, again: how connect() goes on
    // after a warning }, null for none
    property var failure: null
    readonly property string connectErrorSsid: root.failure?.id ?? ""
    readonly property string connectErrorKind: root.failure?.kind ?? ""
    readonly property string connectError: root.failure ? NetworkSignIn.describe(root.failure.kind) : ""
    // The button that belongs to the error, "" for none: fixConnect() does it
    readonly property string connectFix: {
        const [what, text] = NetworkSignIn.remedy(root.connectErrorKind);
        return what === "compatibility" && !root.failure?.uuid ? "" : text;
    }
    // Repairing: which step it tries, then which one worked
    readonly property bool repairing: NetworkSignIn.repairing
    readonly property string repairText: NetworkSignIn.repairText
    readonly property string repaired: root.repair?.worked ?? ""
    // { id: the network or card, worked: what it says when it is done }
    property var repair: null

    function repairOf(id: string, connected: bool): string {
        return id === "" || id !== root.repair?.id ? "" : root.repairText || (connected ? root.repaired : "");
    }

    // Of two tries at once only the newest may say how it ended
    property int tries: 0

    function newTry(): var {
        const mine = ++root.tries;
        root.clearError();
        return answer => mine === root.tries && answer();
    }

    // Which profile each card tried last: { card: uuid }
    property var tried: ({})

    function noteTried(): void {
        for (const [id, d] of Object.entries(Nmcli.deviceInfo)) {
            if (d.uuid !== "")
                root.tried[id] = d.uuid;
        }
    }

    readonly property Connections cardWatch: Connections {
        target: Nmcli

        function onDeviceInfoChanged(): void {
            root.noteTried();
        }
    }

    // This network wants a sign-in on its page
    readonly property bool portal: NetworkSignIn.portal
    readonly property bool portalOpen: NetworkSignIn.portalOpen

    // Airplane mode: ours, because Linux has none. Turning on any radio ends it.
    // Then both radios return to what they were
    readonly property bool airplane: Holds.entered("airplane") && !Nmcli.wifiEnabled && !(Bluetooth.defaultAdapter?.enabled ?? false)
    readonly property var radios: ({
            wifi: { now: () => Nmcli.wifiEnabled, set: on => root.setWifi(on) },
            bluetooth: { now: () => Bluetooth.defaultAdapter?.enabled, set: on => Bluetooth.defaultAdapter && (Bluetooth.defaultAdapter.enabled = on) }
        })

    // Ended by a radio: switching both off by hand later is not airplane mode
    onAirplaneChanged: {
        if (!root.airplane && Holds.entered("airplane"))
            Holds.by("airplane").forEach(thing => Holds.give("airplane", thing, root.radios[thing]?.now()));
    }

    readonly property var ownVpns: VPN.providers.map((p, i) => ({
                index: i,
                name: String(p.displayName || p.name),
                selected: p.id === VPN.selectedProvider,
                connected: p.id === VPN.selectedProvider && VPN.connected,
                busy: p.id === VPN.selectedProvider && (VPN.connecting || VPN.disconnecting),
                error: p.id === VPN.selectedProvider && ["error", "needs-auth"].includes(VPN.status.state) ? String(VPN.status.reason || Tr.tr("An error occurred")) : "",
                own: p,
                ping: p.id === VPN.selectedProvider && VPN.connected ? VPN.pingMs : -1
            }))
    // After them the imported ones, which NetworkManager keeps
    readonly property var savedVpns: Nmcli.dialProfiles.filter(p => p.type === "vpn" || p.type === "wireguard")
    readonly property var vpns: [...root.ownVpns, ...root.savedVpns.map((p, i) => ({
                index: root.ownVpns.length + i,
                name: p.name,
                selected: true,
                connected: p.active,
                busy: root.vpnBusy === p.uuid,
                error: root.vpnFailed === p.uuid ? Tr.tr("Can't connect. If the VPN wants a password, save it with the network editor of the system.") : "",
                own: null,
                ping: -1
            }))]
    property string vpnBusy: ""
    property string vpnFailed: ""

    property int watchers: 0

    function setWifi(on) {
        Nmcli.enableWifi(Boolean(on), null);
    }

    function toggleWifi() {
        root.setWifi(!Nmcli.wifiEnabled);
    }

    function rescan() {
        if (root.wifiProblem === "")
            Nmcli.rescanWifi();
    }

    // Between watch(true) and watch(false) the list is kept fresh via NetworkManager wireless signals
    function watch(on) {
        const prev = root.watchers;
        root.watchers = Math.max(0, prev + (on ? 1 : -1));
        if (prev === 0 && root.watchers > 0 && root.wifiProblem === "")
            Nmcli.rescanWifi();
    }

    onWifiProblemChanged: {
        if (root.watchers > 0 && root.wifiProblem === "")
            Nmcli.rescanWifi();
    }

    function clearError() {
        root.failure = null;
        if (!root.repairing)
            root.repair = null;
    }

    // An empty password uses the saved one. autoconnect: undefined leaves it as it is.
    // anyway: also a network whose encryption anybody can break
    function connect(targetSsid, pw, autoconnect, anyway) {
        const ssid = String(targetSsid ?? "");
        const newest = root.newTry();
        const near = Nmcli.networks.find(n => n.ssid === ssid);
        const known = Nmcli.savedProfile(ssid);
        if (near?.security.includes("802.1X") && !known) {
            root.signIn(ssid);
            return;
        }
        if (near && !known && !anyway && /^(WEP|WPA1)$/.test(near.security.trim())) {
            root.fail(ssid, "weak", "", () => root.connect(ssid, pw, autoconnect, true));
            return;
        }
        Nmcli.joinWifi(ssid, String(pw ?? ""), result => {
            if (!result.success)
                newest(() => root.fail(ssid, near?.security.includes("802.1X") && result.kind === "password" ? "user" : result.kind, result.uuid));
            else if (autoconnect === false)
                root.setAutoconnect(ssid, false);
        });
    }

    function fail(id, kind, uuid, again) {
        root.failure = {
            id,
            kind,
            uuid: uuid ?? "",
            again: again ?? null
        };
    }

    function fixConnect() {
        if (!root.failure)
            return;
        const { id, kind, uuid, again } = root.failure;
        switch (NetworkSignIn.remedy(kind)[0]) {
        case "signin":
            root.clearError();
            root.signIn(id);
            break;
        case "compatibility":
            if (uuid === "")
                break;
            const newest = root.newTry();
            root.repair = { id, worked: "" };
            NetworkSignIn.rescue(uuid, kind, r => {
                root.repair = r.kind === "" ? { id, worked: NetworkSignIn.workedText(r.worked) } : null;
                if (r.kind !== "")
                    newest(() => root.fail(id, r.kind, uuid));
            });
            break;
        case "portal":
            root.openPortal();
            break;
        case "retry":
            if (root.cards.some(c => c.id === id))
                root.setCard(id, true);
            else
                root.connect(id, "");
            break;
        case "anyway":
            again?.();
            break;
        }
    }

    // The sign-in window: a Wi-Fi network by name, or a cable card
    function signIn(ssid) {
        NetworkSignIn.show(String(ssid), "", false);
    }

    function signInHidden(ssid) {
        NetworkSignIn.show(String(ssid), "", true);
    }

    function signInCable(card) {
        NetworkSignIn.show("", String(card), false);
    }

    function openPortal() {
        NetworkSignIn.openPortal();
    }

    // done(null) or done({ compatibility: automatic | old | custom, tls, mac ("", fixed, random, stable, other),
    // frames, wpa2, power (no sleep), dhcp (patient), band ("", 2.4, 5, 6), ipv6, first (before other networks), wifi, hidden, signIn, user, method, domain, unchecked, personal, shares, proxy: none | auto, proxyUrl })
    function readProfile(uuid, done) {
        NetworkSignIn.read(String(uuid), done);
    }

    // changes: some of the same names; they count from the next connection on. done(profile or null)
    function changeProfile(uuid, changes, done) {
        NetworkSignIn.change(String(uuid), changes, done);
    }

    // done({ rows of 0 and 1, error }): the picture a telephone scans
    function shareProfile(uuid, done) {
        NetworkSignIn.share(String(uuid), done);
    }

    // what: school, certificate, key or vpn; done(path)
    function pickFile(what, done) {
        NetworkSignIn.pickFile(String(what), done);
    }

    // done({ success, name, error })
    function importVpn(path, done) {
        NetworkSignIn.importVpn(String(path), done);
    }

    // data: { type: pppoe | gsm, card, apn, user, password, pin, name }; done({ success, error })
    function dial(data, done) {
        NetworkSignIn.dial(data, done);
    }

    // Saved mobile and PPPoE connections: { uuid, type, name, active }
    readonly property var dialUps: Nmcli.dialProfiles.filter(p => ["gsm", "cdma", "pppoe"].includes(p.type))
    // A mobile modem, by USB or in the computer
    readonly property bool hasModem: Object.values(Nmcli.deviceInfo).some(d => d.type === "gsm" || d.type === "cdma")

    function readSaved(): void {
        Nmcli.loadSavedConnections(() => {});
    }

    function setDialUp(uuid, on, done) {
        Nmcli.executeCommand(["--wait", "45", "connection", on ? "up" : "down", "uuid", String(uuid)], said => {
            done?.(said);
            root.readSaved();
        }, "");
    }

    function removeDialUp(uuid) {
        Nmcli.executeCommand(["connection", "delete", "uuid", String(uuid)], root.readSaved, "");
    }

    // security: "" (open), "wpa-psk" (WPA2) or "sae" (WPA3). done({ success, error })
    function addNetwork(ssid, pw, security, done) {
        Nmcli.addHiddenNetwork(String(ssid), String(pw ?? ""), String(security || "none"), true, r => {
            root.readSaved();
            done?.({
                success: r.success,
                error: r.success ? "" : NetworkSignIn.describe(r.kind)
            });
        });
    }

    function disconnect() {
        Nmcli.disconnectFromNetwork();
    }

    function forget(ssid) {
        if (root.connectErrorSsid === ssid)
            root.clearError();
        Nmcli.forgetNetwork(String(ssid), null);
    }

    function setAutoconnect(ssid, on) {
        Nmcli.loadSavedConnections(() => {
            const profile = Nmcli.savedProfile(String(ssid));
            if (profile)
                root.setProfileAutoconnect(profile.uuid, on);
        });
    }

    function setProfileAutoconnect(uuid, on) {
        Nmcli.modifyProfile(String(uuid), "connection.autoconnect", on ? "yes" : "no", null);
    }

    // choice: yes, no or unknown (NetworkManager guesses)
    function setMetered(uuid, choice) {
        Nmcli.modifyProfile(String(uuid), "connection.metered", String(choice), null);
    }

    function setCard(id, on) {
        if (on) {
            const since = Date.now() / 1000 - 1;
            const newest = root.newTry();
            delete root.tried[id];
            Nmcli.bringInterfaceUp(String(id), r => {
                if (r.success)
                    return;
                const wired = Nmcli.savedProfiles.filter(p => p.ssid === "");
                const onlyOne = wired.length === 1 ? wired[0].uuid : "";
                const uuid = root.tried[id] ?? onlyOne;
                const wire = root.cards.find(c => c.id === id)?.kind === "ethernet";
                Nmcli.whyFailed(r, since, kind => newest(() => root.fail(String(id), kind, wire ? uuid : "")));
            });
        } else
            Nmcli.bringInterfaceDown(String(id), null);
    }

    // What went through a card since the computer started, in words
    function isAddress(text: string): bool {
        const parts = text.split(".");
        return parts.length === 4 && parts.every(p => /^\d{1,3}$/.test(p) && Number(p) <= 255);
    }

    // "192.168.1.20/24"
    function isPlace(text: string): bool {
        const [address, length, more] = text.split("/");
        return more === undefined && root.isAddress(address) && /^([1-9]|[12]\d|3[0-2])$/.test(length ?? "");
    }

    readonly property string usage: Nmcli.ethernetDataUsage

    function readUsage(id) {
        Nmcli.getEthernetDataUsage(String(id));
    }

    // done({ method: auto, auto-dns or manual, address (with /prefix), gateway, dns }) or done(null)
    function readAddress(uuid, done) {
        Nmcli.getIpv4Config(String(uuid), done);
    }

    // done({ success, error })
    function writeAddress(uuid, config, done) {
        Nmcli.setIpv4Config(String(uuid), config, done);
    }

    function setAirplane(on) {
        if (on)
            Holds.hold("airplane", root.radios, { wifi: false, bluetooth: false });
        else
            Holds.giveAll("airplane", { wifi: { now: () => false, set: root.radios.wifi.set }, bluetooth: { now: () => false, set: root.radios.bluetooth.set } });
    }

    function toggleVpn(index) {
        const saved = root.savedVpns[index - root.ownVpns.length];
        if (saved) {
            root.vpnBusy = saved.uuid;
            root.vpnFailed = "";
            root.setDialUp(saved.uuid, !saved.active, said => {
                root.vpnBusy = "";
                root.vpnFailed = said.success ? "" : saved.uuid;
            });
            return;
        }
        if (VPN.providers[index]?.id === VPN.selectedProvider)
            VPN.toggle();
        else
            VPN.setActiveProvider(index);
    }

    // data: { name, displayName, interface, connectCmd: [], disconnectCmd: [] }. The built-in names
    // wireguard, warp, tailscale and netbird bring their own commands
    function addVpn(data) {
        VPN.addProvider(data);
    }

    // The same data for one of ownVpns; one that is on starts again when its way changed
    function changeVpn(index, data) {
        const old = VPN.providers[index];
        if (!old)
            return;
        const way = v => JSON.stringify([v.name, v.interface ?? "", Array.from(v.connectCmd ?? []), Array.from(v.disconnectCmd ?? [])]);
        const again = old.id === VPN.selectedProvider && VPN.connected && way(old) !== way(data);
        if (again)
            VPN.disconnect();
        VPN.updateProvider(index, data);
        root.vpnAgain = again;
        root.startVpnAgain();
    }

    property bool vpnAgain: false

    function startVpnAgain(): void {
        if (!root.vpnAgain || VPN.connecting || VPN.disconnecting)
            return;
        root.vpnAgain = false;
        if (!VPN.connected)
            VPN.connect();
    }

    Connections {
        target: VPN

        function onDisconnectingChanged(): void {
            root.startVpnAgain();
        }
    }

    function removeVpn(index) {
        const saved = root.savedVpns[index - root.ownVpns.length];
        if (saved) {
            root.removeDialUp(saved.uuid);
            return;
        }
        const p = VPN.providers[index];
        if (p?.id === VPN.selectedProvider && VPN.connected)
            VPN.disconnect();
        VPN.deleteProvider(index);
    }

    function refreshVpn() {
        VPN.checkStatus();
        if (VPN.connected)
            VPN.refreshStats();
    }

    Kept {
        id: older

        readonly property bool waits: older.settled && Holds.settled && older.stored?.wifi !== undefined

        name: "airplane-mode"
        folder: Paths.state
        onWaitsChanged: {
            if (!older.waits)
                return;
            Holds.enter("airplane");
            Object.keys(root.radios).forEach(thing => Holds.take("airplane", thing, older.stored[thing], false));
            older.put({});
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Network")
    }

    BusWatch {
        enabled: root.watchers > 0 && root.wifiProblem === ""
        service: "org.freedesktop.NetworkManager"
        matches: ["org.freedesktop.NetworkManager.Device.Wireless AccessPointAdded", "org.freedesktop.NetworkManager.Device.Wireless AccessPointRemoved"]
        onReceived: member => {
            if (member !== "NameOwnerChanged")
                wifiRefresh.restart();
        }
    }

    Timer {
        id: wifiRefresh

        interval: 400
        repeat: false
        onTriggered: Nmcli.getNetworks()
    }
}
