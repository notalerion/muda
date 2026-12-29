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
    readonly property string internetText: {
        if (!root.running)
            return Tr.tr("The network service is not running");
        if (!root.connected)
            return Tr.tr("Not connected");
        switch (root.internet) {
        case "portal":
            return Tr.tr("Sign-in required");
        case "limited":
        case "none":
            return Tr.tr("No internet access");
        case "full":
            return Tr.tr("Internet access");
        default:
            return Tr.tr("Connected");
        }
    }

    readonly property var networks: root.active ? Nmcli.networks.map(n => {
        const profile = Nmcli.savedProfile(n.ssid);
        const security = String(n.security ?? "");
        return {
            ssid: String(n.ssid ?? ""),
            bssid: String(n.bssid ?? ""),
            strength: Number(n.strength) || 0,
            active: Boolean(n.active),
            connecting: root.connectingSsid === n.ssid,
            security: security,
            secured: Boolean(security && security !== "--"),
            // A user name is needed too: only the full editor can do that
            enterprise: security.includes("802.1X"),
            band: n.frequency > 5925 ? "6 GHz" : n.frequency > 4900 ? "5 GHz" : "2.4 GHz",
            known: Boolean(profile),
            uuid: profile?.uuid ?? "",
            autoconnect: profile?.autoconnect ?? true
        };
    }).sort((a, b) => (Number(b.active) - Number(a.active)) || (Number(b.connecting) - Number(a.connecting)) || (Number(b.known) - Number(a.known)) || (b.strength - a.strength)) : []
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
    // password, enterprise, range, timeout, address, device, service or other
    property string connectErrorKind: ""

    // Airplane mode: ours, because Linux has none. Turning on any radio ends it.
    // Then both radios return to what they were
    property var before: null
    readonly property bool airplane: root.active && root.before !== null && !Nmcli.wifiEnabled && !(Bluetooth.defaultAdapter?.enabled ?? false)

    readonly property var vpns: root.active ? VPN.providers.map((p, i) => ({
                index: i,
                name: String(p.displayName || p.name),
                selected: p.id === VPN.selectedProvider,
                connected: p.id === VPN.selectedProvider && VPN.connected,
                busy: p.id === VPN.selectedProvider && (VPN.connecting || VPN.disconnecting),
                error: p.id === VPN.selectedProvider && ["error", "needs-auth"].includes(VPN.status.state) ? String(VPN.status.reason || Tr.tr("An error occurred")) : ""
            })) : []

    property int watchers: 0

    function describe(kind) {
        switch (kind) {
        case "password":
            return Tr.tr("The password is not correct. Check it and try again.");
        case "enterprise":
            return Tr.tr("This network needs a user name. Add it with the network editor of the system.");
        case "range":
            return Tr.tr("This network is out of range.");
        case "address":
            return Tr.tr("The network gave this computer no address. Restart the router and try again.");
        case "timeout":
            return Tr.tr("The network did not answer in time. Move closer and try again.");
        case "device":
            return Tr.tr("The Wi-Fi adapter is not ready. Turn Wi-Fi off and on again.");
        case "service":
            return Tr.tr("The network service is not running");
        default:
            return Tr.tr("Can't connect to this network");
        }
    }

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
    }

    // An empty password uses the saved one. autoconnect: undefined leaves it as it is
    function connect(targetSsid, pw, autoconnect) {
        const ssid = String(targetSsid ?? "");
        root.clearError();
        if (Nmcli.networks.some(n => n.ssid === ssid && n.security.includes("802.1X")) && !Nmcli.savedProfile(ssid)) {
            root.fail(ssid, "enterprise");
            return;
        }
        Nmcli.joinWifi(ssid, String(pw ?? ""), result => {
            if (!result.success)
                root.fail(ssid, result.kind);
            else if (autoconnect === false)
                root.setAutoconnect(ssid, false);
        });
    }

    function fail(ssid, kind) {
        root.connectErrorKind = kind;
        root.connectError = root.describe(kind);
        root.connectErrorSsid = ssid;
    }

    // security: "" (open), "wpa-psk" (WPA2) or "sae" (WPA3). done({ success, error })
    function addNetwork(ssid, pw, security, done) {
        Nmcli.addHiddenNetwork(String(ssid), String(pw ?? ""), String(security || "none"), true, r => {
            Nmcli.loadSavedConnections(() => {});
            done?.({
                success: r.success,
                error: r.success ? "" : root.describe(r.kind)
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
        if (on)
            Nmcli.bringInterfaceUp(String(id), null);
        else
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
            root.before = {
                wifi: Nmcli.wifiEnabled,
                bluetooth: adapter?.enabled ?? false
            };
            root.setWifi(false);
            if (adapter)
                adapter.enabled = false;
        } else {
            const back = root.before ?? {};
            root.before = null;
            root.setWifi(back.wifi ?? true);
            if (adapter && back.bluetooth)
                adapter.enabled = true;
        }
        airplaneFile.setText(JSON.stringify(root.before));
    }

    function toggleVpn(index) {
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
        const p = VPN.providers[index];
        if (p?.id === VPN.selectedProvider && VPN.connected)
            VPN.disconnect();
        VPN.deleteProvider(index);
    }

    function refreshVpn() {
        VPN.checkStatus();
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
        command: ["dbus-monitor", "--system", "type='signal',sender='org.freedesktop.NetworkManager',interface='org.freedesktop.NetworkManager.Device.Wireless'"]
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
