// SPDX-License-Identifier: GPL-3.0-or-later
// Signing in to networks, for every style: user name and password of a school or company (802.1X),
// the page of a hotel, why a try failed and what repairs it. network_helper.py does the work with
// NetworkManager; passwords only pass through its input. Windows: modules/signin.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Singleton {
    id: root

    // ---- The sign-in window ----
    property bool open: false
    // One of the two: a Wi-Fi network by name, or a cable card
    property string ssid: ""
    property string card: ""
    property bool hidden: false
    property bool busy: false
    // What it is doing: "", pap, mac, frames, wpa2, tls, all
    property string step: ""
    // Why the last try failed, see describe(); "" for no failure
    property string kind: ""
    property string failedUuid: ""
    // { problem: unknown | name | date | domain (nothing to check it with, not tried yet), server, issuer, sha256 } of a server that is not trusted
    property var certificate: null
    // What a file of the school says: { path, name, help, ssids, method, domains, suffix, user, needsPassword, needsKeyPassword }
    property var cat: null
    // Which step of a repair worked, to tell the user
    property string worked: ""
    readonly property string name: root.ssid || Tr.tr("Ethernet")
    readonly property string errorText: root.kind === "" || root.kind === "certificate" ? "" : root.describe(root.kind)
    readonly property string busyText: root.stepText(root.step)

    signal finished(ssid: string)

    // A file to choose: { title, filters, done }; modules/signin shows the dialog
    property var picking: null

    function pick(title: string, filters: var, done: var): void {
        root.picking = { title, filters, done };
    }

    function pickFile(what: string, done: var): void {
        const kinds = {
            school: [Tr.tr("Select the file of your school"), ["*.eap-config", "*.xml"]],
            certificate: [Tr.tr("Select the certificate of the network"), ["*.pem", "*.crt", "*.cer", "*.der"]],
            key: [Tr.tr("Select your own certificate"), ["*.p12", "*.pfx", "*.pem", "*.key"]],
            vpn: [Tr.tr("Select a WireGuard or OpenVPN file"), ["*.conf", "*.ovpn"]]
        };
        root.picking = {
            title: kinds[what][0],
            filters: kinds[what][1],
            done: done
        };
    }

    // ---- Failures outside of the window ----
    property bool repairing: false
    readonly property string repairText: root.repairing ? root.stepText(root.repairStep) : ""
    property string repairStep: ""

    // ---- Pages that ask for a sign-in ----
    readonly property bool portal: Nmcli.isConnected && (Nmcli.connectivity === "portal" || root.hiddenPortal)
    // Found by asking the DNS of the network itself, because this PC asks another one
    property bool hiddenPortal: false
    readonly property bool portalOpen: portalProc.running
    property string told: ""

    readonly property string helper: Qt.resolvedUrl("network_helper.py").toString().replace(/^file:\/\//, "")

    // done(answer) once, step(name) meanwhile. The request goes through the input and is forgotten
    function ask(request: var, done: var, step: var): var {
        const proc = helperProc.createObject(root, {
            request: JSON.stringify(request),
            done: done,
            step: step ?? null
        });
        proc.running = true;
        return proc;
    }

    // The try of the window, to stop it when the window closes
    property var trying: null
    property bool automatic: true

    function show(ssid: string, card: string, hidden: bool): void {
        if (root.busy)
            return;
        root.ssid = ssid;
        root.card = card;
        root.hidden = hidden;
        root.reset();
        root.cat = null;
        root.open = true;
    }

    function reset(): void {
        root.kind = "";
        root.certificate = null;
        root.worked = "";
        root.step = "";
        root.failedUuid = "";
    }

    function close(): void {
        root.open = false;
        if (root.busy && root.trying)
            root.trying.running = false;
        root.reset();
        root.cat = null;
    }

    // fields: { user, password, method, inner, anonymous, domain, trust, ca, key, clientCert, keyPassword, autoconnect }
    // trust "none" only from the button of the question about the certificate
    function submit(fields: var): void {
        if (root.busy)
            return;
        root.reset();
        root.busy = true;
        root.automatic = fields.autoconnect ?? true;
        root.trying = root.ask(Object.assign({}, fields, {
            do: "signin",
            ssid: root.ssid,
            card: root.card,
            hidden: root.hidden,
            cat: root.cat?.path ?? ""
        }), r => root.answered(r), step => root.step = step);
    }

    // Try with compatibility, from the window
    function repair(): void {
        if (root.busy || root.failedUuid === "")
            return;
        const uuid = root.failedUuid;
        root.busy = true;
        const why = root.kind;
        root.kind = "";
        root.trying = root.ask({
            do: "rescue",
            uuid: uuid,
            autoconnect: root.automatic,
            kind: why
        }, r => root.answered(Object.assign({
            uuid: uuid
        }, r)), step => root.step = step);
    }

    function answered(r: var): void {
        root.busy = false;
        root.trying = null;
        root.step = "";
        if (!root.open) {
            Nmcli.loadSavedConnections(() => {});
            Nmcli.refreshOnConnectionChange();
            return;
        }
        root.kind = r.kind;
        root.certificate = r.certificate ?? null;
        root.failedUuid = r.kind !== "" && !["user", "password", "certificate"].includes(r.kind) ? (r.uuid ?? "") : "";
        Nmcli.loadSavedConnections(() => {});
        Nmcli.refreshOnConnectionChange();
        if (r.kind !== "")
            return;
        root.worked = r.worked ?? "";
        const ssid = root.ssid;
        // With something to tell the window stays until the user closes it
        if (root.worked === "")
            root.close();
        root.finished(ssid);
    }

    function certificateText(problem: string): string {
        switch (problem) {
        case "date":
            return Tr.tr("The certificate of the network is out of date, or the clock of this computer is wrong.");
        case "name":
            return Tr.tr("The network has another name than expected.");
        case "domain":
            return Tr.tr("To check that this is the real network, this computer needs the domain of its server, such as school.edu. Ask the school or company. Without a check, somebody else could take your user name and password.");
        default:
            return Tr.tr("The network shows a certificate that this computer does not know. Without a check, somebody else could take your user name and password. Safer: select the certificate your school or company gives you.");
        }
    }

    function useCat(path: string): void {
        root.reset();
        root.ask({
            do: "cat",
            path: path
        }, r => {
            root.kind = r.kind;
            root.cat = r.kind === "" ? Object.assign({
                path: path
            }, r.cat) : null;
        });
    }

    // ---- One saved network: compatibility, card address, proxy, share ----
    function read(uuid: string, done: var): void {
        root.ask({
            do: "read",
            uuid: uuid
        }, r => done(r.profile ?? null));
    }

    // changes: { compatibility, tls, mac, frames, wpa2, hidden, proxy, proxyUrl }; done(profile or null)
    function change(uuid: string, changes: var, done: var): void {
        root.ask({
            do: "change",
            uuid: uuid,
            set: changes
        }, r => {
            Nmcli.loadSavedConnections(() => {});
            done?.(r.profile ?? null);
        });
    }

    // done({ rows, error })
    function share(uuid: string, done: var): void {
        root.ask({
            do: "share",
            uuid: uuid
        }, r => done({
                rows: r.rows ?? [],
                error: r.kind === "" ? "" : root.describe(r.kind)
            }));
    }

    // done({ success, name, error })
    function importVpn(path: string, done: var): void {
        root.ask({
            do: "import",
            path: path
        }, r => {
            Nmcli.loadSavedConnections(() => {});
            done?.({
                success: r.kind === "",
                name: r.name ?? "",
                error: r.kind === "" ? "" : r.kind === "file" ? Tr.tr("This is not a WireGuard or OpenVPN file.") : r.kind === "plugin" ? Tr.tr("The OpenVPN part of NetworkManager is not installed (networkmanager-openvpn).") : r.kind === "name" ? Tr.tr("The name of a WireGuard file may have 15 letters and no spaces. Rename the file and try again.") : root.describe(r.kind)
            });
        });
    }

    // data: { type: pppoe | gsm, card, apn, user, password, pin, name }; done({ success, error })
    function dial(data: var, done: var): void {
        root.ask(Object.assign({}, data, {
            do: "dial"
        }), r => {
            Nmcli.loadSavedConnections(() => {});
            Nmcli.refreshOnConnectionChange();
            done?.({
                success: r.kind === "",
                error: r.kind === "" ? "" : root.describe(r.kind)
            });
        });
    }

    // ---- Failures of the lists ----
    // After a try with nmcli that did not say enough: looks into the journal. done(kind)
    function explain(since: real, reason: int, done: var): void {
        root.ask({
            do: "explain",
            since: since,
            reason: reason
        }, r => done(r.kind));
    }

    function rescue(uuid: string, kind: string, done: var): void {
        root.repairing = true;
        root.ask({
            do: "rescue",
            uuid: uuid,
            kind: kind
        }, r => {
            root.repairing = false;
            root.repairStep = "";
            Nmcli.loadSavedConnections(() => {});
            Nmcli.refreshOnConnectionChange();
            done(r);
        }, step => root.repairStep = step);
    }

    function stepText(step: string): string {
        switch (step) {
        case "pap":
            return Tr.tr("Trying the other way to send the password...");
        case "mac":
            return Tr.tr("Trying with the real address of the card...");
        case "frames":
            return Tr.tr("Trying without demanding protected management frames...");
        case "wpa2":
            return Tr.tr("Trying with WPA2 only...");
        case "tls":
            return Tr.tr("Trying with older encryption for the sign-in...");
        case "band":
            return Tr.tr("Trying on 2.4 GHz...");
        case "dhcp":
            return Tr.tr("Trying with more time for the address...");
        case "all":
            return Tr.tr("Trying everything for old equipment together...");
        default:
            return Tr.tr("Connecting...");
        }
    }

    function workedText(step: string): string {
        switch (step) {
        case "mac":
            return Tr.tr("Connected. This network wants the real address of the card; that is kept for this network.");
        case "frames":
            return Tr.tr("Connected. This network has no protected management frames; that is kept for this network.");
        case "wpa2":
            return Tr.tr("Connected. This network only works with WPA2; that is kept for this network.");
        case "tls":
            return Tr.tr("Connected. This network uses older encryption for its sign-in (TLS 1.0 or 1.1); that is kept for this network.");
        case "band":
            return Tr.tr("Connected. This network works better on 2.4 GHz; that is kept for this network.");
        case "dhcp":
            return Tr.tr("Connected. The router is slow or strict in giving addresses; more time for it is kept for this network.");
        case "all":
            return Tr.tr("Connected with the settings for old equipment. They are kept for this network.");
        default:
            return "";
        }
    }

    function describe(kind: string): string {
        switch (kind) {
        case "password":
            return Tr.tr("The password is not correct. Check it and try again.");
        case "user":
            return Tr.tr("The network did not accept this user name or password. Many schools want the whole address, such as name@school.edu.");
        case "enterprise":
            return Tr.tr("This network wants a user name and a password.");
        case "certificate":
            return Tr.tr("This computer can't tell if this network is the real one.");
        case "old":
            return Tr.tr("The network uses older encryption than this computer allows.");
        case "refused":
            return Tr.tr("The network refused this device. It may only accept the real address of the card.");
        case "full":
            return Tr.tr("The network has no room for another device. Try again later or closer to another access point.");
        case "range":
            return Tr.tr("This network is out of range.");
        case "country":
            return Tr.tr("This network is not in sight. Linux does not know in which country this computer is, so it leaves out some channels (12, 13 and much of 5 GHz). The country goes into /etc/conf.d/wireless-regdom.");
        case "address":
            return Tr.tr("The network gave this computer no address. The router may be slow or strict, or there is none.");
        case "timeout":
            return Tr.tr("The network did not answer in time. Move closer and try again.");
        case "cable":
            return Tr.tr("The network cable is unplugged");
        case "device":
            return Tr.tr("The Wi-Fi adapter is not ready. Turn Wi-Fi off and on again.");
        case "service":
            return Tr.tr("The network service is not running");
        case "portal":
            return Tr.tr("This network wants a sign-in on its page.");
        case "limited":
            return Tr.tr("Connected, but there is no internet.");
        case "weak":
            return Tr.tr("This network uses old encryption (WEP or the first WPA) that anybody near can break and read along. Only connect if you have no other choice.");
        case "file":
            return Tr.tr("This file can't be used here. Ask the school or company for another one, or check its password.");
        case "values":
            return Tr.tr("NetworkManager did not accept these values. Check them.");
        case "qrencode":
            return Tr.tr("The program qrencode is missing, it draws the code.");
        case "secret":
            return Tr.tr("The password of this network can't be read.");
        case "python":
            return Tr.tr("A part for this is missing: python-gobject.");
        case "gone":
            return Tr.tr("This network is not saved any more.");
        default:
            return Tr.tr("Can't connect to this network");
        }
    }

    // The one button for a failure: [what, text]
    function remedy(kind: string): var {
        switch (kind) {
        case "enterprise":
        case "user":
        case "certificate":
            return ["signin", Tr.tr("Sign in")];
        case "refused":
        case "old":
        case "timeout":
        case "address":
        case "other":
            return ["compatibility", Tr.tr("Try with compatibility")];
        case "portal":
            return ["portal", Tr.tr("Open sign-in page")];
        case "cable":
        case "full":
        case "range":
        case "device":
            return ["retry", Tr.tr("Try again")];
        case "weak":
            return ["anyway", Tr.tr("Connect anyway")];
        default:
            return ["", ""];
        }
    }

    function openPortal(): void {
        if (portalProc.running)
            return;
        // A VPN that is not of NetworkManager: paused here, the others by the helper
        portalProc.vpn = VPN.connected;
        if (portalProc.vpn)
            VPN.disconnect();
        portalProc.request = JSON.stringify({
            do: "portal",
            title: Tr.tr("Sign in to %1").arg(Nmcli.activeConnection),
            note: Tr.tr("This page belongs to the network, not to this computer. It closes by itself when the internet works."),
            vpnNote: Tr.tr("The VPN is off until then."),
            vpn: portalProc.vpn,
            resume: portalProc.vpn ? VPN.active.connectCmd : []
        });
        portalProc.stdinEnabled = true;
        portalProc.running = true;
    }

    // Once per connection, a few seconds after it is there
    function lookForPortal(): void {
        if (Nmcli.isConnected && ["limited", "none", "portal"].includes(Nmcli.connectivity))
            portalWait.restart();
        else
            portalWait.stop();
        if (!Nmcli.isConnected || Nmcli.connectivity === "full")
            root.hiddenPortal = false;
        if (!Nmcli.isConnected)
            root.told = "";
    }

    onPortalChanged: {
        if (!root.portal || root.told === Nmcli.activeConnection)
            return;
        root.told = Nmcli.activeConnection;
        noticeProc.command = ["notify-send", "-a", Tr.tr("Network"), "-i", "network-wireless", "-A", `open=${Tr.tr("Open sign-in page")}`, Tr.tr("Sign in to %1").arg(Nmcli.activeConnection), Tr.tr("This network wants a sign-in on its page before the internet works.")];
        noticeProc.running = true;
    }

    Connections {
        target: Nmcli

        function onConnectivityChanged(): void {
            root.lookForPortal();
        }

        function onActiveConnectionChanged(): void {
            root.hiddenPortal = false;
            root.lookForPortal();
        }
    }

    Timer {
        id: portalWait

        interval: 1500
        onTriggered: {
            if (Nmcli.connectivity !== "portal" && !portalProc.running)
                root.ask({
                    do: "probe"
                }, r => root.hiddenPortal = r.kind === "portal" && Nmcli.isConnected && Nmcli.connectivity !== "full");
        }
    }

    Process {
        id: noticeProc

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "open")
                    root.openPortal();
            }
        }
    }

    // Not one of helperProc: it lives as long as the page is open, and puts DNS and VPN back at its end
    Process {
        id: portalProc

        property string request: ""
        property bool vpn: false

        command: ["python3", "-I", root.helper]
        onStarted: {
            write(request);
            request = "";
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    const off = JSON.parse(line).off ?? [];
                    if (off.length)
                        Quickshell.execDetached(["notify-send", "-a", Tr.tr("Network"), "-i", "network-vpn", Tr.tr("The VPN is still off"), Tr.tr("%1 could not start again after the sign-in page. Connect it by hand.").arg(off.join(", "))]);
                } catch (e) {}
            }
        }
        onExited: {
            if (vpn)
                VPN.connect();
            vpn = false;
            Nmcli.refreshOnConnectionChange();
        }
    }

    Component {
        id: helperProc

        Process {
            id: proc

            property string request
            property var done
            property var step
            property var answer: null

            stdinEnabled: true
            command: ["python3", "-I", root.helper]
            onStarted: {
                write(request);
                request = "";
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    try {
                        const r = JSON.parse(line);
                        if (r.done)
                            proc.answer = r;
                        else
                            proc.step?.(r.step);
                    } catch (e) {}
                }
            }
            onExited: Qt.callLater(() => {
                proc.done?.(proc.answer ?? {
                    kind: "python"
                });
                proc.destroy();
            })
        }
    }
}
