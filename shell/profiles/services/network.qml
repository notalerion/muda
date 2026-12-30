pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    property bool active: false

    // What carries the traffic: "ethernet", "wifi" or "" (nothing). Cable wins
    readonly property string link: {
        if (!root.active || !Nmcli.isConnected)
            return "";
        return Nmcli.deviceInfo[Nmcli.activeInterface]?.type === "ethernet" ? "ethernet" : "wifi";
    }
    readonly property bool connected: root.link !== ""
    readonly property string type: root.link === "ethernet" ? "ethernet" : "wifi"
    // full, portal (a page wants a sign-in), limited, none, unknown (nobody checks)
    readonly property string internet: root.active ? Nmcli.connectivity : "unknown"
    readonly property bool online: root.connected && (root.internet === "full" || root.internet === "unknown")
    readonly property string ssid: root.active ? (Nmcli.active?.ssid ?? "") : ""
    readonly property int strength: root.active ? (Nmcli.active?.strength ?? 0) : 0
    readonly property bool scanning: root.active ? Nmcli.scanning : false

    readonly property bool running: root.active ? Nmcli.serviceRunning : true
    readonly property bool wifiAvailable: root.active && root.cards.some(c => c.kind === "wifi")
    readonly property bool wifiEnabled: root.active ? Nmcli.wifiEnabled && Nmcli.wifiHardwareEnabled : false
    // Why there is no list: service, adapter, switch, airplane, off or "" (there is one)
    readonly property string wifiProblem: {
        if (!root.active)
            return "";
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
        Quickshell.execDetached(["notify-send", "-a", Tr.tr("Network"), "-i", "network-wireless", Tr.tr("Network"), root.wifiProblemText || root.internetText]);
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

    readonly property var networks: {
        if (!root.active)
            return [];
        const bySsid = new Map();
        for (const p of Nmcli.savedProfiles) {
            if (p.ssid.length > 0 && p.name !== Nmcli.hotspotName && !bySsid.has(p.ssid))
                bySsid.set(p.ssid, p);
        }
        return Nmcli.networks.map(n => {
            const profile = bySsid.get(n.ssid) ?? null;
            const security = String(n.security ?? "");
            return {
                ssid: String(n.ssid ?? ""),
                bssid: String(n.bssid ?? ""),
                strength: Number(n.strength) || 0,
                active: Boolean(n.active),
                connecting: root.connectingSsid === n.ssid,
                security: security,
                secured: Boolean(security && security !== "--"),
                // A user name is needed too: connect() opens the sign-in window
                enterprise: security.includes("802.1X"),
                band: n.frequency > 5925 ? "6 GHz" : n.frequency > 4900 ? "5 GHz" : "2.4 GHz",
                known: Boolean(profile),
                uuid: profile?.uuid ?? "",
                autoconnect: profile?.autoconnect ?? true
            };
        }).sort((a, b) => (Number(b.active) - Number(a.active)) || (Number(b.connecting) - Number(a.connecting)) || (Number(b.known) - Number(a.known)) || (b.strength - a.strength));
    }
    // Saved networks, near or not: { uuid, ssid, security, autoconnect, metered }
    readonly property var known: root.active ? Nmcli.savedProfiles.filter(p => p.ssid.length > 0 && p.name !== Nmcli.hotspotName).sort((a, b) => a.ssid.localeCompare(b.ssid)) : []
    // Adapters: { id, kind (wifi or ethernet), connected, connecting, cable, speed (Mbit/s), uuid,
    // profile, autoconnect, metered, meteredChoice (yes, no or unknown), ip, subnet, prefix, gateway, dns, ipv6, mac }
    readonly property var cards: root.active ? Object.keys(Nmcli.deviceInfo).map(id => {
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
    }).filter(c => c.kind === "wifi" || c.kind === "ethernet") : []

    readonly property string connectingSsid: root.active ? (Nmcli.joiningSsid || Nmcli.connectingSsid()) : ""
    property string connectError: ""
    property string connectErrorSsid: ""
    // See NetworkSignIn.describe
    property string connectErrorKind: ""
    property string connectErrorUuid: ""
    // The button that belongs to the error, "" for none: fixConnect() does it
    readonly property string connectFix: root.connectErrorSsid === "" || root.connectErrorUuid === "" && NetworkSignIn.remedy(root.connectErrorKind)[0] === "compatibility" ? "" : NetworkSignIn.remedy(root.connectErrorKind)[1]
    // Repairing: which step it tries, then which one worked
    readonly property bool repairing: NetworkSignIn.repairing
    readonly property string repairText: NetworkSignIn.repairText
    property string repaired: ""

    // This network wants a sign-in on its page
    readonly property bool portal: root.active && NetworkSignIn.portal
    readonly property bool portalOpen: NetworkSignIn.portalOpen

    // Airplane mode: ours, because Linux has none. Turning on any radio ends it.
    // Then both radios return to what they were
    property var before: null
    readonly property bool airplane: root.active && root.before !== null && !Nmcli.wifiEnabled && !(Bluetooth.defaultAdapter?.enabled ?? false)

    // Ended by a radio: switching both off by hand later is not airplane mode
    onAirplaneChanged: {
        if (root.active && !root.airplane && root.before !== null) {
            root.before = null;
            airplaneFile.setText("null");
        }
    }

    readonly property var ownVpns: root.active ? VPN.providers.map((p, i) => ({
                index: i,
                name: String(p.displayName || p.name),
                selected: p.id === VPN.selectedProvider,
                connected: p.id === VPN.selectedProvider && VPN.connected,
                busy: p.id === VPN.selectedProvider && (VPN.connecting || VPN.disconnecting),
                error: p.id === VPN.selectedProvider && ["error", "needs-auth"].includes(VPN.status.state) ? String(VPN.status.reason || Tr.tr("An error occurred")) : ""
            })) : []
    // After them the imported ones, which NetworkManager keeps
    readonly property var savedVpns: root.active ? Nmcli.dialProfiles.filter(p => p.type === "vpn" || p.type === "wireguard") : []
    readonly property var vpns: [...root.ownVpns, ...root.savedVpns.map((p, i) => ({
                index: root.ownVpns.length + i,
                name: p.name,
                selected: true,
                connected: p.active,
                busy: root.vpnBusy === p.uuid,
                error: root.vpnFailed === p.uuid ? Tr.tr("Can't connect. If the VPN wants a password, save it with the network editor of the system.") : ""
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
        if (prev === 0 && root.watchers > 0 && root.active && root.wifiProblem === "")
            Nmcli.rescanWifi();
    }

    onWifiProblemChanged: {
        if (root.active && root.watchers > 0 && root.wifiProblem === "")
            Nmcli.rescanWifi();
    }

    function clearError() {
        root.connectError = "";
        root.connectErrorSsid = "";
        root.connectErrorKind = "";
        root.connectErrorUuid = "";
        root.repaired = "";
    }

    // An empty password uses the saved one. autoconnect: undefined leaves it as it is.
    // anyway: also a network whose encryption anybody can break
    function connect(targetSsid, pw, autoconnect, anyway) {
        const ssid = String(targetSsid ?? "");
        root.clearError();
        const near = Nmcli.networks.find(n => n.ssid === ssid);
        const known = Nmcli.savedProfile(ssid);
        if (near?.security.includes("802.1X") && !known) {
            root.signIn(ssid);
            return;
        }
        if (near && !known && !anyway && /^(WEP|WPA1)$/.test(near.security.trim())) {
            root.weakTry = [ssid, String(pw ?? ""), autoconnect];
            root.fail(ssid, "weak", "");
            return;
        }
        Nmcli.joinWifi(ssid, String(pw ?? ""), result => {
            if (!result.success)
                root.fail(ssid, near?.security.includes("802.1X") && result.kind === "password" ? "user" : result.kind, result.uuid);
            else if (autoconnect === false)
                root.setAutoconnect(ssid, false);
        });
    }

    // What connect() was asked before the warning; forgotten with the answer
    property var weakTry: null

    function fail(ssid, kind, uuid) {
        root.connectErrorKind = kind;
        root.connectError = NetworkSignIn.describe(kind);
        root.connectErrorUuid = uuid ?? "";
        root.connectErrorSsid = ssid;
    }

    function fixConnect() {
        const ssid = root.connectErrorSsid;
        const uuid = root.connectErrorUuid;
        const why = root.connectErrorKind;
        const again = root.weakTry;
        root.weakTry = null;
        switch (NetworkSignIn.remedy(root.connectErrorKind)[0]) {
        case "signin":
            root.clearError();
            root.signIn(ssid);
            break;
        case "compatibility":
            if (uuid === "")
                break;
            root.clearError();
            NetworkSignIn.rescue(uuid, why, r => {
                if (r.kind === "")
                    root.repaired = NetworkSignIn.workedText(r.worked);
                else
                    root.fail(ssid, r.kind, uuid);
            });
            break;
        case "portal":
            root.openPortal();
            break;
        case "retry":
            if (root.cards.some(c => c.id === ssid))
                root.setCard(ssid, true);
            else
                root.connect(ssid, "");
            break;
        case "anyway":
            if (again)
                root.connect(again[0], again[1], again[2], true);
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
    readonly property var dialUps: root.active ? Nmcli.dialProfiles.filter(p => ["gsm", "cdma", "pppoe"].includes(p.type)) : []
    // A mobile modem, by USB or in the computer
    readonly property bool hasModem: root.active && Object.values(Nmcli.deviceInfo).some(d => d.type === "gsm" || d.type === "cdma")

    function setDialUp(uuid, on) {
        Nmcli.executeCommand(["--wait", "45", "connection", on ? "up" : "down", "uuid", String(uuid)], () => Nmcli.loadSavedConnections(() => {}), "");
    }

    function removeDialUp(uuid) {
        Nmcli.executeCommand(["connection", "delete", "uuid", String(uuid)], () => Nmcli.loadSavedConnections(() => {}), "");
    }

    // security: "" (open), "wpa-psk" (WPA2) or "sae" (WPA3). done({ success, error })
    function addNetwork(ssid, pw, security, done) {
        Nmcli.addHiddenNetwork(String(ssid), String(pw ?? ""), String(security || "none"), true, r => {
            Nmcli.loadSavedConnections(() => {});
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
            root.clearError();
            Nmcli.bringInterfaceUp(String(id), r => {
                if (r.success)
                    return;
                const uuid = Nmcli.savedProfiles.find(p => p.ssid === "")?.uuid ?? "";
                NetworkSignIn.explain(since, parseInt(/\((\d+)\)/.exec(r.error)?.[1] ?? "0", 10), kind => {
                    const known = kind === "other" || kind === "python" ? Nmcli.failureKind(r.error) : kind;
                    root.fail(String(id), known, root.cards.find(c => c.id === id)?.kind === "ethernet" ? uuid : "");
                });
            });
        } else
            Nmcli.bringInterfaceDown(String(id), null);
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
        const adapter = Bluetooth.defaultAdapter;
        if (on) {
            // Asked twice: the radios are going off already, that is not how they were
            if (root.airplane || airplaneSoon.running)
                return;
            airplaneSoon.restart();
            root.before = {
                wifi: Nmcli.wifiEnabled,
                bluetooth: adapter?.enabled ?? false
            };
            root.setWifi(false);
            if (adapter)
                adapter.enabled = false;
        } else {
            const back = root.before ?? {};
            airplaneSoon.stop();
            root.before = null;
            root.setWifi(back.wifi ?? true);
            if (adapter && back.bluetooth)
                adapter.enabled = true;
        }
        airplaneFile.setText(JSON.stringify(root.before));
    }

    function toggleVpn(index) {
        const saved = root.savedVpns[index - root.ownVpns.length];
        if (saved) {
            root.vpnBusy = saved.uuid;
            root.vpnFailed = "";
            Nmcli.executeCommand(["--wait", "45", "connection", saved.active ? "down" : "up", "uuid", saved.uuid], r => {
                root.vpnBusy = "";
                root.vpnFailed = r.success ? "" : saved.uuid;
                Nmcli.loadSavedConnections(() => {});
            }, "");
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
    }

    Timer {
        id: airplaneSoon

        interval: 3000
    }

    // Survives a restart of the shell and of the computer
    FileView {
        id: airplaneFile

        path: root.active ? `${Paths.state}/airplane-mode.json` : ""
        printErrors: false
        onLoaded: {
            try {
                root.before = JSON.parse(text());
            } catch (e) {
                root.before = null;
            }
        }
    }

    Process {
        id: wifiMonitor

        running: root.active && root.watchers > 0 && root.wifiProblem === ""
        command: [
            "dbus-monitor", "--system",
            "type='signal',sender='org.freedesktop.NetworkManager',interface='org.freedesktop.NetworkManager.Device.Wireless',member='AccessPointAdded'",
            "type='signal',sender='org.freedesktop.NetworkManager',interface='org.freedesktop.NetworkManager.Device.Wireless',member='AccessPointRemoved'"
        ]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("AccessPointAdded") || line.includes("AccessPointRemoved"))
                    wifiRefresh.restart();
            }
        }
    }

    Timer {
        id: wifiRefresh

        interval: 400
        repeat: false
        onTriggered: Nmcli.getNetworks()
    }
}
