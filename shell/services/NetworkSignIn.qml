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
import qs.pieces
import qs.profiles.services
import qs.utils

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
    readonly property string errorText: root.kind === "certificate" ? "" : root.errorOf(root.kind)
    readonly property string busyText: root.stepText(root.step)

    signal finished(ssid: string)

    function pickFile(what: string, done: var): void {
        const kinds = {
            school: [Tr.tr("Select the file of your school"), ["*.eap-config", "*.xml"]],
            certificate: [Tr.tr("Select the certificate of the network"), ["*.pem", "*.crt", "*.cer", "*.der"]],
            key: [Tr.tr("Select your own certificate"), ["*.p12", "*.pfx", "*.pem", "*.key"]],
            vpn: [Tr.tr("Select a WireGuard or OpenVPN file"), ["*.conf", "*.ovpn"]]
        };
        FilePick.ask(...kinds[what], done);
    }

    // ---- Failures outside of the window ----
    property bool repairing: false
    readonly property string repairText: root.repairing ? root.stepText(root.repairStep) : ""
    property string repairStep: ""

    // ---- Pages that ask for a sign-in ----
    readonly property bool portal: Nmcli.isConnected && (Nmcli.connectivity === "portal" || root.hiddenPortal)
    // Found by asking the DNS of the network itself, because this PC asks another one
    property bool hiddenPortal: false
    property bool portalOpen: false
    property bool guarded: false
    property string told: ""

    readonly property string helper: Qt.resolvedUrl("network_helper.py").toString().replace(/^file:\/\//, "")

    // done(answer) once, step(name) meanwhile. The request goes through the input and is forgotten
    function ask(request: var, done: var, step: var): var {
        return helperProc.createObject(root, {
            request: JSON.stringify(request),
            done: done,
            step: step ?? null,
            running: true
        });
    }

    // The try of the window, to stop it when the window closes
    property var trying: null
    property bool automatic: true

    signal otherNetwork()

    function show(ssid: string, card: string, hidden: bool): void {
        if (root.busy)
            return;
        const other = root.open && (ssid !== root.ssid || card !== root.card);
        root.ssid = ssid;
        root.card = card;
        root.hidden = hidden;
        root.reset();
        root.cat = null;
        root.open = true;
        if (other)
            root.otherNetwork();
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
        Nmcli.readAll();
        if (!root.open)
            return;
        root.kind = r.kind;
        root.certificate = r.certificate ?? null;
        root.failedUuid = ["", "user", "password", "certificate"].includes(r.kind) ? "" : r.uuid ?? "";
        if (r.kind !== "")
            return;
        root.worked = r.worked ?? "";
        const ssid = root.ssid;
        // With something to tell the window stays until the user closes it
        if (root.worked === "")
            root.close();
        root.finished(ssid);
    }

    readonly property var certificateTexts: ({
            date: Tr.tr("The certificate of the network is out of date, or the clock of this computer is wrong."),
            name: Tr.tr("The network has another name than expected."),
            domain: Tr.tr("To check that this is the real network, this computer needs the domain of its server, such as school.edu. Ask the school or company. Without a check, somebody else could take your user name and password."),
            unknown: Tr.tr("The network shows a certificate that this computer does not know. Without a check, somebody else could take your user name and password. Safer: select the certificate your school or company gives you.")
        })

    function certificateText(problem: string): string {
        return certificateTexts[problem] ?? certificateTexts.unknown;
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

    // Another password for a saved Wi-Fi; one that does not work leaves the profile as it was. done(kind)
    function renew(uuid: string, password: string, done: var): void {
        root.ask({
            do: "password",
            uuid: uuid,
            password: password
        }, r => done(r.kind));
    }

    // ---- Failures of the lists ----
    // After a try with nmcli that did not say enough: looks into the journal. said: its error, with the number of the reason. done(kind)
    function explain(since: real, said: string, done: var): void {
        const reason = parseInt(/\((\d+)\)/.exec(said)?.[1] ?? "0", 10);
        explainProc.createObject(root, {
            sinceSec: String(Math.floor(since)),
            reasonCode: String(reason),
            done: done,
            running: true
        });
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
            Nmcli.readAll();
            done(r);
        }, step => root.repairStep = step);
    }

    // What it says while it tries a step, and when that step was the one that worked
    readonly property var steps: ({
            pap: [Tr.tr("Trying the other way to send the password..."), ""],
            mac: [Tr.tr("Trying with the real address of the card..."), Tr.tr("Connected. This network wants the real address of the card; that is kept for this network.")],
            frames: [Tr.tr("Trying without demanding protected management frames..."), Tr.tr("Connected. This network has no protected management frames; that is kept for this network.")],
            wpa2: [Tr.tr("Trying with WPA2 only..."), Tr.tr("Connected. This network only works with WPA2; that is kept for this network.")],
            tls: [Tr.tr("Trying with older encryption for the sign-in..."), Tr.tr("Connected. This network uses older encryption for its sign-in (TLS 1.0 or 1.1); that is kept for this network.")],
            band: [Tr.tr("Trying on 2.4 GHz..."), Tr.tr("Connected. This network works better on 2.4 GHz; that is kept for this network.")],
            dhcp: [Tr.tr("Trying with more time for the address..."), Tr.tr("Connected. The router is slow or strict in giving addresses; more time for it is kept for this network.")],
            all: [Tr.tr("Trying everything for old equipment together..."), Tr.tr("Connected with the settings for old equipment. They are kept for this network.")]
        })

    function stepText(step: string): string {
        return steps[step]?.[0] ?? Tr.tr("Connecting...");
    }

    function workedText(step: string): string {
        return steps[step]?.[1] ?? "";
    }

    // Each kind of failure: what it says, and the one button for it
    readonly property var failures: ({
            password: [Tr.tr("The password is not correct. Check it and try again."), ""],
            user: [Tr.tr("The network did not accept this user name or password. Many schools want the whole address, such as name@school.edu."), "signin"],
            enterprise: [Tr.tr("This network wants a user name and a password."), "signin"],
            certificate: [Tr.tr("This computer can't tell if this network is the real one."), "signin"],
            old: [Tr.tr("The network uses older encryption than this computer allows."), "compatibility"],
            refused: [Tr.tr("The network refused this device. It may only accept the real address of the card."), "compatibility"],
            full: [Tr.tr("The network has no room for another device. Try again later or closer to another access point."), "retry"],
            range: [Tr.tr("This network is out of range."), "retry"],
            country: [Tr.tr("This network is not in sight. Linux does not know in which country this computer is, so it leaves out some channels (12, 13 and much of 5 GHz). The country goes into /etc/conf.d/wireless-regdom."), ""],
            address: [Tr.tr("The network gave this computer no address. The router may be slow or strict, or there is none."), "compatibility"],
            timeout: [Tr.tr("The network did not answer in time. Move closer and try again."), "compatibility"],
            cable: [Tr.tr("The network cable is unplugged"), "retry"],
            device: [Tr.tr("The Wi-Fi adapter is not ready. Turn Wi-Fi off and on again."), "retry"],
            service: [Tr.tr("The network service is not running"), ""],
            portal: [Tr.tr("This network wants a sign-in on its page."), "portal"],
            limited: [Tr.tr("Connected, but there is no internet."), ""],
            weak: [Tr.tr("This network uses old encryption (WEP or the first WPA) that anybody near can break and read along. Only connect if you have no other choice."), "anyway"],
            file: [Tr.tr("This file can't be used here. Ask the school or company for another one, or check its password."), ""],
            values: [Tr.tr("NetworkManager did not accept these values. Check them."), ""],
            qrencode: [Tr.tr("The program qrencode is missing, it draws the code."), ""],
            secret: [Tr.tr("The password of this network can't be read."), ""],
            python: [Tr.tr("A part for this is missing: python-gobject."), ""],
            gone: [Tr.tr("This network is not saved any more."), ""],
            other: [Tr.tr("Can't connect to this network"), "compatibility"]
        })
    readonly property var remedies: ({
            signin: Tr.tr("Sign in"),
            compatibility: Tr.tr("Try with compatibility"),
            portal: Tr.tr("Open sign-in page"),
            retry: Tr.tr("Try again"),
            anyway: Tr.tr("Connect anyway")
        })

    function describe(kind: string): string {
        return (failures[kind] ?? failures.other)[0];
    }

    function errorOf(kind: string): string {
        return kind === "" ? "" : describe(kind);
    }

    // [what, text]
    function remedy(kind: string): var {
        const what = failures[kind]?.[1] ?? "";
        return [what, remedies[what] ?? ""];
    }

    // The helper lives as long as the page is open, and puts DNS and VPN back at its end
    function openPortal(bySecurity: bool): void {
        if (portalOpen)
            return;
        portalOpen = true;
        let paused = false;
        const network = Nmcli.activeConnection;
        const page = ask({
            do: "portal",
            title: Tr.tr("Sign in to %1").arg(Nmcli.activeConnection),
            note: Tr.tr("This page belongs to the network, not to this computer. It closes by itself when the internet works."),
            vpnNote: Tr.tr("The VPN is off until then."),
            vpn: VPN.connected,
            resume: VPN.connected ? VPN.active.connectCmd : [],
            guard: root.guarded || bySecurity ? [`${Paths.modules}/security/security.py`, "portal", "5"] : []
        }, r => {
            portalOpen = false;
            root.pausing = null;
            notices.takeBack("resting");
            root.tellGuard(r);
            if (r.off?.length)
                notices.tell(Tr.tr("The VPN is still off"), Tr.tr("%1 could not start again after the sign-in page. Connect it by hand.").arg(r.off.join(", ")), "network-vpn");
            if (paused)
                VPN.connect();
            Nmcli.refreshOnConnectionChange();
        }, step => {
            if (step === "pause") {
                paused = VPN.connected;
                if (paused)
                    VPN.disconnect();
                root.pausing = page;
            } else if (step === "resting") {
                notices.tell(Tr.tr("Sign in to %1").arg(network), Tr.tr("The VPN is off until then."), "network-vpn", {
                    about: "resting"
                });
            }
        });
        page.holdsInput = true;
    }

    // The helper that waits for the VPN to be off; the end of its input lets it go on
    property var pausing: null
    readonly property bool vpnRests: root.pausing !== null && !VPN.disconnecting

    onVpnRestsChanged: {
        if (root.vpnRests)
            root.pausing.holdsInput = false;
    }

    function tellGuard(r: var): void {
        const why = String(r.why ?? "");
        if (r.needless)
            notices.tell(Tr.tr("No sign-in needed"), Tr.tr("This network lets this computer out. If pages still don't open, the tunnel or VPN gives no answer."), "network-wireless");
        else if (why !== "" && why !== "cancelled")
            notices.tell(Tr.tr("The sign-in page could not be opened"), why.startsWith("missing:") ? Tr.tr("%1 is not installed.").arg(why.slice(8)) : Tr.tr("Security did not open a way for it."), "network-wireless");
    }

    // Once per connection, a few seconds after it is there
    function lookForPortal(): void {
        if (root.told !== Nmcli.activeConnection)
            notices.takeBack("portal");
        signedInYet.limitedTries = 0;
        if (!Internet.quiet && Nmcli.isConnected && ["limited", "none", "portal"].includes(Nmcli.connectivity))
            portalWait.restart();
        else
            portalWait.stop();
        if (!Nmcli.isConnected || Nmcli.connectivity === "full") {
            root.hiddenPortal = false;
            root.told = "";
        }
    }

    onPortalChanged: {
        if (!root.portal) {
            notices.takeBack("portal");
            return;
        }
        if (root.told === Nmcli.activeConnection)
            return;
        const network = Nmcli.activeConnection;
        root.told = network;
        notices.tell(Tr.tr("Sign in to %1").arg(Nmcli.activeConnection), Tr.tr("This network wants a sign-in on its page before the internet works."), "network-wireless", {
            about: "portal",
            buttons: [["open", Tr.tr("Open sign-in page")]],
            pressed: () => {
                if (root.portal && Nmcli.activeConnection === network)
                    root.openPortal(false);
            }
        });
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
        id: signedInYet

        property int portalTries: 0
        property int limitedTries: 0

        interval: root.portal ? (portalTries < 24 ? 5000 : 30000) : (limitedTries === 0 ? 15000 : limitedTries === 1 ? 45000 : 120000)
        repeat: true
        running: !Internet.quiet && Nmcli.isConnected && !root.portalOpen && (root.portal || (Nmcli.connectivity === "limited" && limitedTries < 3))
        onRunningChanged: {
            if (!running)
                portalTries = 0;
        }
        onTriggered: {
            if (root.portal)
                portalTries += 1;
            else
                limitedTries += 1;
            Nmcli.executeCommand(["networking", "connectivity", "check"], () => {}, "");
        }
    }

    Timer {
        id: portalWait

        interval: 1500
        onTriggered: {
            if (!Internet.quiet && Nmcli.connectivity !== "portal" && !root.portalOpen)
                probeProc.createObject(root, { running: true });
        }
    }

    Component {
        id: probeProc

        Process {
            id: pproc

            property var answer: null

            command: ["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" net-probe; fi; printf "{\"do\":\"probe\"}\\n" | exec python3 -I "$2"', "sh", Paths.pulse, root.helper]
            stdout: SplitParser {
                onRead: line => {
                    const r = Json.read(line, null, "net-probe");
                    if (r?.done)
                        pproc.answer = r;
                }
            }
            onRunningChanged: {
                if (!running)
                    Qt.callLater(() => {
                        const r = pproc.answer ?? { kind: "limited" };
                        root.hiddenPortal = r.kind === "portal" && Nmcli.isConnected && Nmcli.connectivity !== "full";
                        pproc.destroy();
                    });
            }
        }
    }
    Component {
        id: explainProc

        Process {
            id: eproc

            property string sinceSec: "0"
            property string reasonCode: "0"
            property var done: null
            property var answer: null

            command: ["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" net-explain "$3" "$4" 0; fi; printf "{\"do\":\"explain\",\"since\":%s,\"reason\":%s}\\n" "$3" "$4" | exec python3 -I "$2"', "sh", Paths.pulse, root.helper, eproc.sinceSec, eproc.reasonCode]
            stdout: SplitParser {
                onRead: line => {
                    const r = Json.read(line, null, "net-explain");
                    if (r?.done)
                        eproc.answer = r;
                }
            }
            onRunningChanged: {
                if (!running)
                    Qt.callLater(() => {
                        eproc.done?.((eproc.answer ?? { kind: "other" }).kind);
                        eproc.destroy();
                    });
            }
        }
    }


    Notices {
        id: notices

        app: Tr.tr("Network")
    }

    Component {
        id: helperProc

        Process {
            id: proc

            property string request
            property var done
            property var step
            property var answer: null
            property bool asked: false
            property bool holdsInput: false

            stdinEnabled: !proc.asked || proc.holdsInput
            command: ["python3", "-I", root.helper]
            onStarted: {
                write(`${request}\n`);
                request = "";
                proc.asked = true;
            }
            stdout: SplitParser {
                onRead: line => {
                    const r = Json.read(line, null, "sign-in");
                    if (r?.done)
                        proc.answer = r;
                    else if (r)
                        proc.step?.(r.step);
                }
            }
            onRunningChanged: {
                if (!running)
                    Qt.callLater(proc.over);
            }

            function over(): void {
                proc.done?.(proc.answer ?? {
                    kind: "python"
                });
                proc.destroy();
            }
        }
    }
}
