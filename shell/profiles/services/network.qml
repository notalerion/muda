pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Caelestia.I18n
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
            const secured = !root.withoutPassword.test(n.security);
            const enterprise = n.security.includes("802.1X");
            return Object.assign({}, n, {
                connecting: root.connectingSsid === n.ssid,
                shortestKey: n.security.includes("WEP") ? 5 : 8,
                secured: secured,
                // connect() with "" would fail: ask for the password first
                needsKey: secured && !enterprise && (!profile || passwords.refused.includes(n.ssid)),
                refusedText: passwords.textOf(n.ssid),
                // A user name is needed too: connect() opens the sign-in window
                enterprise: enterprise,
                band: n.frequency > 5925 ? "6 GHz" : n.frequency > 4900 ? "5 GHz" : "2.4 GHz",
                known: Boolean(profile),
                uuid: profile?.uuid ?? "",
                autoconnect: profile?.autoconnect ?? true
            });
        }).sort((a, b) => (Number(b.active) - Number(a.active)) || (Number(b.connecting) - Number(a.connecting)) || (Number(b.known) - Number(a.known)) || (b.strength - a.strength));
    }
    signal listWanted

    // The network whose field a list opens, once
    property string wantedSsid: ""

    function takeWanted(ssid: string): bool {
        if (ssid === "" || ssid !== root.wantedSsid)
            return false;
        root.wantedSsid = "";
        return true;
    }

    WifiPassword {
        id: passwords

        onPressed: ssid => {
            root.wantedSsid = ssid;
            root.listWanted();
        }
    }

    // Saved networks, near or not: { uuid, ssid, security, autoconnect, metered }
    readonly property var known: [...Nmcli.savedWifi].sort((a, b) => a.ssid.localeCompare(b.ssid))
    // Adapters, each what Nmcli.deviceInfo says of it and more: { id, kind (wifi or ethernet), connected, connecting, cable, speed (Mbit/s), uuid,
    // profile, autoconnect, metered, meteredChoice (yes, no or unknown), ip, subnet, prefix, gateway, dns, ipv6, mac }
    readonly property var cards: Object.keys(Nmcli.deviceInfo).map(id => {
        const d = Nmcli.deviceInfo[id];
        const profile = Nmcli.savedProfiles.find(p => p.uuid === d.uuid);
        return Object.assign({}, d, {
            id: id,
            kind: d.software ? "" : d.type,
            connected: d.state === 100,
            connecting: d.state >= 40 && d.state < 100,
            profile: d.connection,
            autoconnect: profile?.autoconnect ?? true,
            meteredChoice: String(profile?.metered ?? "unknown")
        });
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
    // Of a list that shows no failure and may be gone when the try ends: asks for the password and says whether it could.
    // What is left comes as a notice
    property var askKey: null

    function newTry(askKey: var): var {
        const mine = ++root.tries;
        root.askKey = askKey ?? null;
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

    Connections {
        target: Nmcli

        function onDeviceInfoChanged(): void {
            root.noteTried();
        }
    }

    // This network wants a sign-in on its page
    readonly property bool portal: NetworkSignIn.portal
    readonly property bool portalOpen: NetworkSignIn.portalOpen
    // Security lets nothing out beside a tunnel, or sends links through one
    property bool shut: false
    property bool guarded: false
    // Behind a shut door nobody can see whether the network has a page, so the way to it is offered
    readonly property bool canSignIn: root.portal || root.shut && root.connected && ["limited", "none"].includes(root.internet)

    Binding {
        target: NetworkSignIn
        property: "guarded"
        value: root.guarded
    }

    // Airplane mode: ours, because Linux has none. Turning on any radio ends it.
    // Then both radios return to what they were
    readonly property bool grounded: Holds.entered("airplane") && !Nmcli.wifiEnabled && !(Bluetooth.defaultAdapter?.enabled ?? false)
    property var lastWay: null
    readonly property bool airplane: root.grounded || root.lastWay?.doing === "airplane"
    readonly property var radios: ({
            wifi: { now: () => Nmcli.wifiEnabled, set: on => root.setWifi(on) },
            bluetooth: { now: () => Bluetooth.defaultAdapter?.enabled, set: on => Bluetooth.defaultAdapter && (Bluetooth.defaultAdapter.enabled = on) }
        })

    // Ended by a radio: switching both off by hand later is not airplane mode
    onGroundedChanged: {
        if (!root.grounded && Holds.entered("airplane"))
            Holds.by("airplane").forEach(thing => Holds.give("airplane", thing, root.radios[thing]?.now()));
    }

    readonly property var ownVpns: VPN.providers.map((p, i) => ({
                key: `own ${p.id}`,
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
                key: `saved ${p.uuid}`,
                index: root.ownVpns.length + i,
                name: p.name,
                selected: true,
                connected: p.active,
                busy: root.vpnBusy === p.uuid,
                error: root.vpnFailed !== p.uuid ? "" : root.vpnAfterRestart ? Tr.tr("Can't connect. The system was updated: restart the computer, then try again.") : Tr.tr("Can't connect. If the VPN wants a password, save it with the network editor of the system."),
                own: null,
                ping: -1
            }))]
    property string vpnBusy: ""
    property string vpnFailed: ""
    property bool vpnAfterRestart: false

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

    // Between watch(true) and watch(false) the list is kept fresh
    function watch(on) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (root.watchers === 0)
            root.clearError();
    }

    Binding {
        target: Nmcli
        property: "watched"
        value: root.watchers > 0 && root.wifiProblem === ""
    }

    function clearError() {
        root.failure = null;
        notices.takeBack("failure");
        if (!root.repairing)
            root.repair = null;
    }

    // An empty password uses the saved one. autoconnect: undefined leaves it as it is.
    // anyway: also a network whose encryption anybody can break. askKey: see there
    function connect(targetSsid, pw, autoconnect, anyway, askKey) {
        const ssid = String(targetSsid ?? "");
        const newest = root.newTry(askKey);
        const near = Nmcli.networks.find(n => n.ssid === ssid);
        const known = Nmcli.savedProfile(ssid);
        if (near?.security.includes("802.1X") && !known) {
            root.signIn(ssid);
            return;
        }
        if (near && !known && !anyway && /^(WEP|WPA1)$/.test(near.security.trim())) {
            root.fail(ssid, "weak", "", () => root.connect(ssid, pw, autoconnect, true, askKey));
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
        if (root.askKey || root.watchers === 0)
            root.tellFailure(root.failure);
    }

    function tellFailure(failure: var): void {
        if (failure.kind === "password" && root.askKey?.()) {
            root.clearError();
            return;
        }
        notices.tell(failure.id, root.connectError, "network-wireless", {
            about: "failure",
            buttons: root.connectFix === "" ? [] : [["fix", root.connectFix]],
            pressed: () => failure === root.failure && root.fixConnect()
        });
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
            const newest = root.newTry(root.askKey);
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
                root.connect(id, "", undefined, false, root.askKey);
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
        NetworkSignIn.openPortal(false);
    }

    // done(null) or done({ compatibility: automatic | old | custom, tls, mac ("", fixed, random, stable, other),
    // frames, wpa2, power (no sleep), dhcp (patient), band ("", 2.4, 5, 6), ipv6, first (before other networks), wifi, hidden, signIn, user, method, domain, unchecked, personal, shares, proxy: none | auto, proxyUrl })
    function readProfile(uuid, done) {
        NetworkSignIn.ask({ do: "read", uuid: String(uuid) }, r => done(r.profile ?? null));
    }

    // changes: some of the same names; they count from the next connection on. done(profile or null)
    function changeProfile(uuid, changes, done) {
        NetworkSignIn.ask({ do: "change", uuid: String(uuid), set: changes }, r => done?.(r.profile ?? null));
    }

    // done({ rows of 0 and 1, error }): the picture a telephone scans
    function shareProfile(uuid, done) {
        NetworkSignIn.ask({ do: "share", uuid: String(uuid) }, r => done({ rows: r.rows ?? [], error: NetworkSignIn.errorOf(r.kind) }));
    }

    // what: school, certificate, key or vpn; done(path)
    function pickFile(what, done) {
        NetworkSignIn.pickFile(String(what), done);
    }

    readonly property var importErrors: ({
            file: Tr.tr("This is not a WireGuard or OpenVPN file."),
            plugin: Tr.tr("The OpenVPN part of NetworkManager is not installed (networkmanager-openvpn)."),
            name: Tr.tr("The name of a WireGuard file may have 15 letters and no spaces. Rename the file and try again.")
        })

    // done({ success, name, error })
    function importVpn(path, done) {
        NetworkSignIn.ask({ do: "import", path: String(path) }, r => done?.({
                success: r.kind === "",
                name: r.name ?? "",
                error: root.importErrors[r.kind] ?? NetworkSignIn.errorOf(r.kind)
            }));
    }

    // data: { type: pppoe | gsm, card, apn, user, password, pin, name }; done({ success, error })
    function dial(data, done) {
        NetworkSignIn.ask(Object.assign({}, data, { do: "dial" }), r => done?.({ success: r.kind === "", error: NetworkSignIn.errorOf(r.kind) }));
    }

    // Saved mobile and PPPoE connections: { uuid, type, name, active }
    readonly property var dialUps: Nmcli.dialProfiles.filter(p => ["gsm", "cdma", "pppoe"].includes(p.type))
    // A mobile modem, by USB or in the computer
    readonly property bool hasModem: Object.values(Nmcli.deviceInfo).some(d => d.type === "gsm" || d.type === "cdma")

    function readSaved(): void {
        Nmcli.loadSavedConnections(() => {});
    }

    function setDialUp(uuid, on, done) {
        Nmcli.executeCommand(["--wait", "45", "connection", on ? "up" : "down", "uuid", String(uuid)], done, "");
    }

    function removeDialUp(uuid) {
        Nmcli.executeCommand(["connection", "delete", "uuid", String(uuid)], null, "");
    }

    // security: "" (open), "wpa-psk" (WPA2) or "sae" (WPA3). done({ success, error })
    function addNetwork(ssid, pw, security, done, hidden = true) {
        Nmcli.addHiddenNetwork(String(ssid), String(pw ?? ""), String(security || "none"), hidden, r => done?.({
                success: r.success,
                error: r.success ? "" : NetworkSignIn.describe(r.kind)
            }));
    }

    function disconnect() {
        const card = root.cards.find(c => c.kind === "wifi" && c.connected && c.profile !== Nmcli.hotspotName);
        if (card)
            Nmcli.executeCommand(["connection", "down", "uuid", card.uuid]);
    }

    function forget(ssid) {
        if (root.connectErrorSsid === ssid)
            root.clearError();
        Nmcli.deleteProfiles(Nmcli.savedProfiles.filter(p => p.ssid !== "" && p.ssid === ssid).map(p => p.uuid));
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
            Nmcli.executeCommand(["device", "connect", String(id)], r => {
                if (r.success)
                    return;
                const wired = Nmcli.savedProfiles.filter(p => p.ssid === "");
                const onlyOne = wired.length === 1 ? wired[0].uuid : "";
                const uuid = root.tried[id] ?? onlyOne;
                const wire = root.cards.find(c => c.id === id)?.kind === "ethernet";
                Nmcli.whyFailed(r, since, kind => newest(() => root.fail(String(id), kind, wire ? uuid : "")));
            });
        } else
            Nmcli.executeCommand(["device", "disconnect", String(id)]);
    }

    function isAddress(text: string): bool {
        const parts = text.split(".");
        return parts.length === 4 && parts.every(p => /^\d{1,3}$/.test(p) && Number(p) <= 255);
    }

    // "192.168.1.20/24"
    function isPlace(text: string): bool {
        const [address, length, more] = text.split("/");
        return more === undefined && root.isAddress(address) && /^([1-9]|[12]\d|3[0-2])$/.test(length ?? "");
    }

    // What went through a card since the computer started, in words
    property string usage: ""

    function readUsage(id) {
        const dir = `/sys/class/net/${id}/statistics`;
        counter.call([`${dir}/rx_bytes`, `${dir}/tx_bytes`], said => {
            const bytes = said.text.trim().split("\n").map(n => parseInt(n, 10));
            root.usage = bytes.length === 2 ? Units.formatBytes(bytes[0] + bytes[1]) : "";
        });
    }

    HelperProcess {
        id: counter

        script: "cat"
        text: true
        latest: true
    }

    // done({ method: auto, auto-dns or manual, address (with /prefix), gateway, dns }) or done(null)
    function readAddress(uuid, done) {
        if (!uuid)
            return done(null);
        Nmcli.executeCommand(["-t", "-f", "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns", "connection", "show", String(uuid)], result => {
            const b = Nmcli.terseBlocks(result.output)[0];
            if (!result.success || !b)
                return done(null);
            const field = key => Nmcli.given(b[`ipv4.${key}`]);
            const method = field("method") || "auto";
            done({
                method: method === "auto" && field("ignore-auto-dns") === "yes" ? "auto-dns" : method,
                address: field("addresses").split(",")[0].trim(),
                gateway: field("gateway"),
                dns: field("dns").split(/[;,]/).map(d => d.trim()).filter(d => d.length > 0).join(", ")
            });
        });
    }

    // config as readAddress gives it; a connection in use starts again with it, another only keeps it. done({ success, error })
    function writeAddress(uuid, config, done) {
        const manual = config.method === "manual";
        const ownDns = manual || config.method === "auto-dns";
        const dns = (config.dns ?? "").split(",").map(d => d.trim()).filter(d => d.length > 0).join(" ");
        Nmcli.executeCommand(["connection", "modify", String(uuid), "ipv4.method", manual ? "manual" : "auto", "ipv4.addresses", manual ? config.address ?? "" : "", "ipv4.gateway", manual ? config.gateway ?? "" : "", "ipv4.dns", ownDns ? dns : "", "ipv4.ignore-auto-dns", ownDns ? "yes" : "no"], result => {
            if (result.success && Object.values(Nmcli.deviceInfo).some(d => d.uuid === uuid && d.state >= 40))
                Nmcli.executeCommand(["connection", "up", String(uuid)], done);
            else
                done?.(result);
        });
    }

    function setAirplane(on) {
        if (!on)
            root.lastWay?.drop();
        else if (Bluetooth.defaultAdapter?.enabled && root.lastWay?.stops("airplane", ""))
            return;
        root.switchAirplane(on);
    }

    function switchAirplane(on) {
        if (on)
            Holds.hold("airplane", root.radios, { wifi: false, bluetooth: false });
        else
            Holds.giveAll("airplane", { wifi: { now: () => false, set: root.radios.wifi.set }, bluetooth: { now: () => false, set: root.radios.bluetooth.set } });
    }

    HelperProcess {
        id: core

        script: `file://${Paths.core}`
    }

    function toggleVpn(index) {
        const saved = root.savedVpns[index - root.ownVpns.length];
        if (saved) {
            root.vpnBusy = saved.uuid;
            root.vpnFailed = "";
            root.vpnAfterRestart = false;
            root.setDialUp(saved.uuid, !saved.active, said => {
                root.vpnBusy = "";
                root.vpnFailed = said.success ? "" : saved.uuid;
                if (!said.success)
                    core.call(["devices", "undriven"], kernel => root.vpnAfterRestart = Boolean(kernel.boot), null);
            });
            return;
        }
        if (VPN.providers[index]?.id === VPN.selectedProvider)
            VPN.toggle();
        else
            VPN.setActiveProvider(index);
    }

    function connectVpn(key: string): void {
        const vpn = root.vpns.find(v => v.key === key);
        if (vpn && !vpn.connected && !vpn.busy)
            root.toggleVpn(vpn.index);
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
}
