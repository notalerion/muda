pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services
import qs.profiles.services

// New: Quickshell.Networking stays dead when NetworkManager starts after the shell or starts again, and knows no band, address or saved profile
// https://github.com/quickshell-mirror/quickshell/blob/v0.3.0/src/network/nm/backend.cpp#L51
Singleton {
    id: root

    property bool serviceRunning: true
    // full, portal, limited, none or unknown
    property string connectivity: "unknown"
    property bool wifiEnabled: true
    // Off means a switch or key of the machine blocks Wi-Fi
    property bool wifiHardwareEnabled: true

    // Every network card: interface name -> { type, state, stateText, connection, uuid, iface (where its traffic is: a modem has another name there), mac, metered, software, ap,
    // cable, speed (Mbit/s), metric, ip, subnet, prefix, gateway, dns, ipv6 }
    property var deviceInfo: ({})
    // The card that carries the traffic, or ""
    readonly property string activeInterface: carrier(deviceInfo)
    readonly property string activeConnection: deviceInfo[activeInterface]?.connection ?? ""
    readonly property bool isConnected: activeInterface !== ""
    // The way out counts what it loads; modules/metered.py says the same to programs
    readonly property bool metered: deviceInfo[activeInterface]?.metered ?? false
    // An iPhone gives this address to itself, and no sign that NetworkManager knows: https://bbs.archlinux.org/viewtopic.php?id=257480
    readonly property string iphone: "172.20.10.1"
    readonly property bool wired: Object.values(deviceInfo).some(d => d.type === "ethernet" && !d.software && d.state === 100)

    property var networks: [] // { active, strength, frequency, ssid, bssid, security }
    readonly property var active: networks.find(n => n.active) ?? null
    readonly property bool scanning: scanner.busy

    // Saved Wi-Fi and cable profiles: { uuid, name, ssid, security, autoconnect, metered }
    property list<var> savedProfiles: []
    readonly property var savedWifi: savedProfiles.filter(p => p.ssid.length > 0 && p.name !== hotspotName)
    // Saved VPN, mobile and PPPoE connections: { uuid, type, name, active }
    property list<var> dialProfiles: []
    // Profiles that never worked yet, kept only for a repair
    property list<string> unfinished: []
    // The network that joinWifi is connecting to, or ""
    property string joiningSsid: ""

    // Our own access point (profiles/services/hotspot.qml): not a network to join
    readonly property string hotspotName: "muda-hotspot"
    readonly property int noWayOut: 100000

    // kind as in failureKind, "" when it worked
    signal joined(ssid: string, kind: string)
    // A card, [path, state, state before, reason], or a connection, [path, state, reason], in the numbers of NetworkManager
    signal moved(what: list<string>)

    // Somebody looks at the list of Wi-Fi networks
    property bool watched: false

    onWatchedChanged: {
        if (root.watched)
            root.rescanWifi();
    }

    // The values of one line of `nmcli -t`; a colon inside a value comes as "\\:"
    function terseFields(line: string): list<string> {
        const out = [""];
        for (let i = 0; i < line.length; i++) {
            if (line[i] === "\\" && i + 1 < line.length)
                out[out.length - 1] += line[++i];
            else if (line[i] === ":")
                out.push("");
            else
                out[out.length - 1] += line[i];
        }
        return out;
    }

    // Blocks of `KEY:value` lines, separated by an empty line; these values are not escaped
    function terseBlocks(output: string): list<var> {
        return output.split("\n\n").map(block => {
            const values = {};
            for (const line of block.split("\n")) {
                const at = line.indexOf(":");
                if (at > 0)
                    values[line.slice(0, at)] = line.slice(at + 1).trim();
            }
            return values;
        }).filter(values => Object.keys(values).length > 0);
    }

    // What went wrong, for a text of our own (NetworkSignIn.describe): password, range, timeout,
    // address, device, service, enterprise or other
    function failureKind(text: string): string {
        return failureWords.find(([, words]) => words.test(text))?.[0] ?? "other";
    }

    // The journal knows more than nmcli says; without it the word of nmcli stays
    function whyFailed(result: var, since: real, done: var): void {
        const said = failureKind(`${result.error}\n${result.output}`);
        NetworkSignIn.explain(since, result.error, kind => done(["other", "python", "service"].includes(kind) ? said : kind));
    }

    readonly property var failureWords: [
        ["password", /no secrets|secrets were required|no valid secrets|passwords or encryption keys|802-11-wireless-security\.psk/i],
        ["enterprise", /802\.1x|wireless-security\.key-mgmt/i],
        ["range", /no network with ssid|could not be found|not find/i],
        ["address", /IP configuration/i],
        ["service", /not running/i],
        ["device", /no wi-?fi device|no suitable device|device not available/i],
        ["timeout", /timeout/i]
    ]

    // What joinWifi and addHiddenNetwork answer
    function outcome(result: var, kind: string, uuid: string): var {
        return {
            success: result.success,
            error: result.success ? "" : result.error,
            exitCode: result.exitCode,
            kind: kind,
            needsPassword: kind === "password",
            uuid: uuid
        };
    }

    function subnetMask(prefix: string): string {
        const bits = parseInt(prefix, 10);
        return bits >= 0 && bits <= 32 ? [0, 8, 16, 24].map(before => 256 - 2 ** (8 - Math.max(0, Math.min(8, bits - before)))).join(".") : "";
    }

    // nmcli says "--" for nothing
    function given(value: var): string {
        return value === undefined || value === "--" ? "" : value;
    }

    // callback({ success, output, error, exitCode }). A secret goes through the input of nmcli, because every program can read command lines
    function executeCommand(args: list<string>, callback: var, secret: var): void {
        const proc = commandProc.createObject(root, {
            command: ["nmcli", ...args],
            callback: callback ?? null,
            secret: secret || "",
            stdinEnabled: !!secret
        });
        proc.running = true;
    }

    function readDevice(b: var): var {
        const field = key => given(b[key]);
        const list = start => Object.keys(b).filter(k => k.startsWith(start)).map(field).filter(v => v !== "");
        const [ip, prefix] = (list("IP4.ADDRESS")[0] ?? "").split("/");
        const state = field("GENERAL.STATE");
        return {
            type: field("GENERAL.TYPE"),
            state: parseInt(state, 10) || 0,
            stateText: state.replace(/^\d+\s*\((.*)\)$/, "$1"),
            connection: field("GENERAL.CONNECTION"),
            uuid: field("GENERAL.CON-UUID"),
            iface: field("GENERAL.IP-IFACE"),
            path: field("GENERAL.DBUS-PATH"),
            mac: field("GENERAL.HWADDR"),
            metered: field("GENERAL.METERED").startsWith("yes") || field("GENERAL.METERED") === "no (guessed)" && field("IP4.GATEWAY") === root.iphone,
            software: field("GENERAL.IS-SOFTWARE") === "yes",
            ap: field("WIFI-PROPERTIES.AP") === "yes",
            cable: field("WIRED-PROPERTIES.CARRIER") === "on",
            speed: parseInt(field("CAPABILITIES.SPEED"), 10) || 0,
            metric: Math.min(...[...list("IP4.ROUTE"), ...list("IP6.ROUTE")].filter(r => /dst = (0\.0\.0\.0|::)\/0/.test(r)).map(r => parseInt(/mt = (\d+)/.exec(r)?.[1] ?? "9999", 10)), noWayOut),
            ip: ip ?? "",
            prefix: prefix ?? "",
            subnet: subnetMask(prefix ?? ""),
            gateway: field("IP4.GATEWAY"),
            dns: list("IP4.DNS"),
            ipv6: (list("IP6.ADDRESS")[0] ?? "").split("/")[0]
        };
    }

    // The one with the first way out; if none says so the cable, then Wi-Fi, then a phone or modem
    function carrier(info: var): string {
        const cards = Object.keys(info).filter(k => info[k].state === 100 && !info[k].software && info[k].connection !== hotspotName).sort((a, b) => info[a].metric - info[b].metric);
        return cards.find(k => info[k].metric < noWayOut) ?? ["ethernet", "wifi", "gsm", "bt"].map(t => cards.find(k => info[k].type === t)).find(k => k) ?? "";
    }

    function readDevices(callback: var): void {
        executeCommand(["-t", "-f", "RUNNING,CONNECTIVITY,WIFI-HW,WIFI", "general", "status"], general => {
            const state = terseFields(general.output.trim());
            root.serviceRunning = general.exitCode !== 8;
            root.connectivity = root.serviceRunning ? (state[1] || "unknown") : "unknown";
            if (state.length >= 4) {
                root.wifiHardwareEnabled = state[2] !== "disabled";
                root.wifiEnabled = state[3] === "enabled";
            }
            executeCommand(["-t", "-f", "GENERAL,CAPABILITIES,WIFI-PROPERTIES,WIRED-PROPERTIES,IP4,IP6", "device", "show"], result => {
                const info = {};
                for (const b of terseBlocks(result.output))
                    if (b["GENERAL.DEVICE"])
                        info[b["GENERAL.DEVICE"]] = readDevice(b);
                if (JSON.stringify(info) !== JSON.stringify(root.deviceInfo))
                    root.deviceInfo = info;
                callback?.();
            });
        });
    }

    // Without a scan, which would hold the answer back for seconds; rescanWifi does that
    function getNetworks(callback: var): void {
        executeCommand(["-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "device", "wifi", "list", "--rescan", "no"], result => {
            showNetworks(result.success ? result.output : "");
            callback?.();
        });
    }

    function showNetworks(output: string): void {
        const own = Object.values(deviceInfo).some(d => d.connection === hotspotName) ? savedProfiles.find(p => p.name === hotspotName)?.ssid : undefined;
        const best = new Map();
        for (const line of output.split("\n").filter(l => l.length > 0)) {
            const [active, strength, frequency, name, bssid, security] = terseFields(line);
            const n = {
                active: active === "yes",
                strength: parseInt(strength, 10) || 0,
                frequency: parseInt(frequency, 10) || 0,
                ssid: (name ?? "").trim(),
                bssid: (bssid ?? "").trim(),
                security: (security ?? "").trim()
            };
            const other = best.get(n.ssid);
            if (n.ssid !== "" && n.ssid !== own && (!other || (n.active === other.active ? n.strength > other.strength : n.active)))
                best.set(n.ssid, n);
        }
        const list = [...best.values()];
        if (JSON.stringify(list) !== JSON.stringify(root.networks))
            root.networks = list;
    }

    function rescanWifi(): void {
        if (!scanner.busy)
            scanner.call(["device", "wifi", "list", "--rescan", "yes"], () => root.getNetworks());
    }

    function refreshOnConnectionChange(): void {
        stateReader.ask();
    }

    function readAll(): void {
        savedReader.ask();
        refreshOnConnectionChange();
    }

    function loadSavedConnections(callback: var): void {
        savedReader.ask(callback);
    }

    function readProfiles(tries: int, done: var): void {
        executeCommand(["-t", "-f", "UUID,TYPE,NAME,ACTIVE,STATE,ACTIVE-PATH", "connection", "show"], result => {
            if (!result.success)
                return done(false);
            const rows = result.output.trim().split("\n").filter(l => l.length > 0).map(terseFields);
            const uuids = rows.filter(r => r[1] === "802-11-wireless" || r[1] === "802-3-ethernet").map(r => r[0]);
            root.dialProfiles = rows.filter(r => ["vpn", "wireguard", "gsm", "cdma", "pppoe"].includes(r[1])).map(r => ({
                        uuid: r[0],
                        type: r[1],
                        name: r[2],
                        active: r[3] === "yes",
                        stands: r[4] === "activated",
                        path: r[5] ?? ""
                    }));
            if (uuids.length === 0) {
                root.savedProfiles = [];
                done(true);
                return;
            }
            executeCommand(["-t", "-f", "connection.id,connection.uuid,connection.autoconnect,connection.metered,802-11-wireless.ssid,802-11-wireless-security.key-mgmt", "connection", "show", ...uuids], shown => {
                const blocks = terseBlocks(shown.output).filter(b => b["connection.uuid"]);
                const deletedMeanwhile = blocks.length < uuids.length;
                if (deletedMeanwhile && tries > 1)
                    return readProfiles(tries - 1, done);
                const profiles = blocks.map(b => ({
                            uuid: b["connection.uuid"],
                            name: b["connection.id"] ?? "",
                            ssid: b["802-11-wireless.ssid"] ?? "",
                            security: b["802-11-wireless-security.key-mgmt"] ?? "",
                            autoconnect: b["connection.autoconnect"] !== "no",
                            metered: b["connection.metered"] ?? "unknown"
                        }));
                if (JSON.stringify(profiles) !== JSON.stringify(root.savedProfiles))
                    root.savedProfiles = profiles;
                done(!deletedMeanwhile);
            });
        });
    }

    // The newest saved profile of a network, or null
    function savedProfile(ssid: string): var {
        return savedWifi.find(p => p.ssid === ssid) ?? null;
    }

    function connectingSsid(): string {
        return Object.values(deviceInfo).find(d => d.type === "wifi" && d.stateText.startsWith("connecting"))?.connection ?? "";
    }

    // Joins a network and answers when it is over. Without a password it uses the saved one.
    // callback({ success, error, exitCode, kind, needsPassword, uuid }), kind as in failureKind
    function joinWifi(ssid: string, password: string, callback: var): void {
        root.joiningSsid = ssid;
        // Read again first: a profile that is not in the list counts as left behind and may be deleted
        loadSavedConnections(whole => {
            const isKnown = p => p.ssid === ssid;
            const wasKnown = !whole || savedProfiles.some(isKnown);
            const since = Date.now() / 1000 - 1;
            const end = (result, kind) => loadSavedConnections(() => {
                const profile = savedProfiles.find(isKnown);
                settleProfile(profile, result.success, wasKnown, kind);
                if (root.joiningSsid === ssid)
                    root.joiningSsid = "";
                root.joined(ssid, kind);
                callback?.(outcome(result, kind, profile?.uuid ?? ""));
            });
            const saved = savedProfiles.find(isKnown);
            if (password && ["wpa-psk", "sae"].includes(saved?.security))
                return NetworkSignIn.renew(saved.uuid, password, kind => end({ success: kind === "", error: kind, exitCode: kind === "" ? 0 : 1 }, kind));
            executeCommand([...(password ? ["--ask"] : []), "--wait", "45", "device", "wifi", "connect", ssid], result => {
                const said = result.success ? "" : failureKind(`${result.error}\n${result.output}`);
                const finish = kind => end(result, kind);
                const neverAsked = said === "password" && !password && !wasKnown;
                if (!neverAsked && ["other", "timeout", "password", "range"].includes(said))
                    whyFailed(result, since, finish);
                else
                    finish(said);
            }, password);
        });
    }

    // nmcli leaves a profile behind when a first try fails. With a wrong password it goes; else it keeps
    // the password for a repair or another try, but does not try by itself
    function settleProfile(profile: var, success: bool, wasKnown: bool, kind: string): void {
        if (!profile)
            return;
        if (success && unfinished.includes(profile.uuid)) {
            root.unfinished = unfinished.filter(u => u !== profile.uuid);
            modifyProfile(profile.uuid, "connection.autoconnect", "yes", null);
        } else if (!success && !wasKnown && ["password", "enterprise", "range"].includes(kind)) {
            deleteProfiles([profile.uuid]);
        } else if (!success && !wasKnown) {
            root.unfinished = [...unfinished, profile.uuid];
            modifyProfile(profile.uuid, "connection.autoconnect", "no", null);
        }
    }

    // security: none, sae (WPA3 only) or anything else for WPA2. Older profiles of the same
    // network go only when the new one works; one that does not work is not kept.
    // callback({ success, error, exitCode, kind, needsPassword })
    function addHiddenNetwork(ssid: string, password: string, security: string, hidden: bool, callback: var): void {
        const isSecure = !!security && security !== "none";
        const answer = (result, uuid) => callback?.(outcome(result, result.success ? "" : failureKind(`${result.error}\n${result.output}`), uuid));
        const keys = isSecure ? ["802-11-wireless-security.key-mgmt", security === "sae" ? "sae" : "wpa-psk"] : [];
        executeCommand(["connection", "add", "type", "wifi", "con-name", ssid, "ifname", "*", "ssid", ssid, "802-11-wireless.hidden", hidden ? "yes" : "no", ...keys], added => {
            const uuid = /\(([0-9a-f-]{36})\)/.exec(added.output)?.[1] ?? "";
            if (!added.success || uuid === "")
                return answer(added, "");
            root.joiningSsid = ssid;
            executeCommand([...(isSecure ? ["--ask"] : []), "--wait", "45", "connection", "up", "uuid", uuid], result => loadSavedConnections(() => {
                    if (root.joiningSsid === ssid)
                        root.joiningSsid = "";
                    deleteProfiles(result.success ? savedProfiles.filter(p => p.ssid === ssid && p.uuid !== uuid).map(p => p.uuid) : [uuid]);
                    answer(result, result.success ? uuid : "");
                }), isSecure ? password : "");
        });
    }

    function deleteProfiles(uuids: var, callback: var): void {
        if (uuids.length > 0)
            executeCommand(["connection", "delete", ...uuids], callback);
    }

    // key: a name of nmcli, such as connection.autoconnect
    function modifyProfile(uuid: string, key: string, value: string, callback: var): void {
        executeCommand(["connection", "modify", "uuid", uuid, key, value], callback);
    }

    function enableWifi(enabled: bool, callback: var): void {
        executeCommand(["radio", "wifi", enabled ? "on" : "off"], result => {
            if (result.success)
                root.wifiEnabled = enabled;
            callback?.(result);
        });
    }

    function toggleWifi(callback: var): void {
        enableWifi(!wifiEnabled, callback);
    }

    Component.onCompleted: {
        readAll();
    }

    Reader {
        id: stateReader

        read: done => root.readDevices(() => {
            if (root.serviceRunning && root.wifiEnabled && root.wifiHardwareEnabled)
                return root.getNetworks(done);
            root.showNetworks("");
            done();
        })
    }

    Reader {
        id: listReader

        read: done => root.getNetworks(done)
    }

    Reader {
        id: savedReader

        read: done => root.readProfiles(3, done)
    }

    BusWatch {
        service: "org.freedesktop.NetworkManager"
        matches: ["org.freedesktop.NetworkManager DeviceAdded", "org.freedesktop.NetworkManager DeviceRemoved", "org.freedesktop.NetworkManager.Device StateChanged", "org.freedesktop.NetworkManager.Connection.Active StateChanged", "org.freedesktop.NetworkManager.VPN.Connection VpnStateChanged", "org.freedesktop.NetworkManager.Settings NewConnection", "org.freedesktop.NetworkManager.Settings ConnectionRemoved", "org.freedesktop.NetworkManager.Settings.Connection Updated", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.NetworkManager"]
        onReceived: (member, names) => {
            if (member === "StateChanged")
                root.moved(names);
            if (member === "PropertiesChanged" && !names.some(n => ["State", "Connectivity", "PrimaryConnection", "WirelessEnabled", "WirelessHardwareEnabled"].includes(n)))
                return;
            if (["NameOwnerChanged", "NewConnection", "ConnectionRemoved", "Updated"].includes(member) || ((root.dialProfiles.length > 0 || savedReader.busy) && member.endsWith("StateChanged")))
                savedReader.ask();
            stateReader.ask();
        }
    }

    BusWatch {
        enabled: root.watched
        service: "org.freedesktop.NetworkManager"
        matches: ["AccessPointAdded", "AccessPointRemoved"].map(member => `org.freedesktop.NetworkManager.Device.Wireless ${member}`)
        onReceived: member => {
            if (member !== "NameOwnerChanged")
                listReader.ask();
        }
    }

    HelperProcess {
        id: scanner

        script: "nmcli"
        text: true
    }

    Component {
        id: commandProc

        Process {
            id: proc

            property var callback
            property string secret

            environment: ({
                    LANG: "C.UTF-8",
                    LC_ALL: "C.UTF-8",
                    LANGUAGE: "C.UTF-8"
                })
            stdout: StdioCollector {
                id: said
            }
            stderr: StdioCollector {
                id: complained
            }
            onStarted: {
                if (!stdinEnabled)
                    return;
                write(`${secret}\n`);
                secret = "";
                stdinEnabled = false;
            }
            onExited: code => Qt.callLater(() => {
                proc.callback?.({
                    success: code === 0,
                    output: said.text,
                    error: complained.text.trim(),
                    exitCode: code
                });
                proc.destroy();
            })
        }
    }

    component Reader: QtObject {
        required property var read
        property bool busy: false
        property var waiting: []

        function ask(done: var): void {
            waiting = [...waiting, done];
            if (!busy)
                readOnce();
        }

        function readOnce(): void {
            const asked = waiting;
            waiting = [];
            busy = true;
            read(whole => {
                busy = false;
                for (const done of asked)
                    done?.(whole);
                if (waiting.length > 0 && !busy)
                    readOnce();
            });
        }
    }
}
