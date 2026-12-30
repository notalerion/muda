pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services

Singleton {
    id: root

    property var deviceStatus: null
    property var wirelessInterfaces: []
    property var ethernetInterfaces: []
    property bool isConnected: false
    readonly property bool connecting: wirelessInterfaces.some(i => isConnectingState(i.state))
    property string activeInterface: ""
    property string activeConnection: ""
    property bool wifiEnabled: true
    readonly property bool scanning: rescanProc.running
    readonly property list<AccessPoint> networks: []
    readonly property AccessPoint active: networks.find(n => n.active) ?? null
    property list<string> savedConnections: []
    property list<string> savedConnectionSsids: []
    // Map of saved Wi-Fi SSID (lowercased) -> security type
    property var savedConnectionSecurity: ({})

    property var pendingConnection: null
    property var wirelessDeviceDetails: null
    property var ethernetDeviceDetails: null
    property string ethernetDataUsage: ""
    // Link speed of the active ethernet interface (from sysfs), e.g. "1 Gbps".
    property string ethernetSpeed: ""
    readonly property list<EthernetDevice> ethernetDevices: []
    readonly property EthernetDevice activeEthernet: ethernetDevices.find(d => d.connected) ?? null
    // True when at least one wired device has a carrier (cable plugged in).
    // nmcli reports "unavailable" for ethernet NICs with no link, so we treat
    // anything other than that as a usable connection.
    readonly property bool hasAvailableEthernet: ethernetDevices.some(d => d.state !== "unavailable")
    property list<var> activeProcesses: []
    property bool _refreshInFlight: false
    property bool _refreshQueued: false

    // NetworkManager itself, from `general status`
    property bool serviceRunning: true
    // full, portal, limited, none or unknown
    property string connectivity: "unknown"
    // Off means a switch or key of the machine blocks Wi-Fi
    property bool wifiHardwareEnabled: true
    // Every network card: interface name -> { type, state, connection, uuid, mac, metered,
    // software, cable, speed (Mbit/s), ipAddress, subnet, prefix, gateway, dns, ipv6 }
    property var deviceInfo: ({})
    // Saved Wi-Fi and cable profiles: { uuid, name, ssid, security, autoconnect, metered }
    property list<var> savedProfiles: []
    // Saved VPN, mobile and PPPoE connections: { uuid, type, name, active }
    property list<var> dialProfiles: []
    // Profiles that never worked yet, kept only for a repair
    property list<string> unfinished: []
    // The network that joinWifi is connecting to, or ""
    property string joiningSsid: ""

    readonly property alias connectionCheckTimer: connectionCheckTimer
    readonly property alias immediateCheckTimer: immediateCheckTimer

    // Constants
    readonly property string deviceTypeWifi: "wifi"
    readonly property string deviceTypeEthernet: "ethernet"
    readonly property string connectionTypeWireless: "802-11-wireless"
    readonly property string nmcliCommandDevice: "device"
    readonly property string nmcliCommandConnection: "connection"
    readonly property string nmcliCommandWifi: "wifi"
    readonly property string nmcliCommandRadio: "radio"
    readonly property string deviceStatusFields: "DEVICE,TYPE,STATE,CONNECTION"
    readonly property string connectionListFields: "NAME,TYPE"
    readonly property string wirelessSsidField: "802-11-wireless.ssid"
    readonly property string networkListFields: "SSID,SIGNAL,SECURITY"
    readonly property string networkDetailFields: "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY"
    readonly property string securityKeyMgmt: "802-11-wireless-security.key-mgmt"
    readonly property string securityPsk: "802-11-wireless-security.psk"
    readonly property string keyMgmtWpaPsk: "wpa-psk"
    // Our own access point (profiles/services/hotspot.qml): not a network to join
    readonly property string hotspotName: "muda-hotspot"
    readonly property string connectionParamType: "type"
    readonly property string connectionParamConName: "con-name"
    readonly property string connectionParamIfname: "ifname"
    readonly property string connectionParamSsid: "ssid"
    readonly property string connectionParamPassword: "password"
    readonly property string connectionParamBssid: "802-11-wireless.bssid"
    readonly property string connectionParamHidden: "802-11-wireless.hidden"

    signal connectionFailed(string ssid)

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
        if (/no secrets|secrets were required|no valid secrets|passwords or encryption keys|802-11-wireless-security\.psk/i.test(text))
            return "password";
        if (/802\.1x|wireless-security\.key-mgmt/i.test(text))
            return "enterprise";
        if (/no network with ssid|could not be found|not find/i.test(text))
            return "range";
        if (/IP configuration/i.test(text))
            return "address";
        if (/not running/i.test(text))
            return "service";
        if (/no wi-?fi device|no suitable device|device not available/i.test(text))
            return "device";
        if (/timeout/i.test(text))
            return "timeout";
        return "other";
    }

    function detectPasswordRequired(error: string): bool {
        if (!error || error.length === 0) {
            return false;
        }

        return (error.includes("Secrets were required") || error.includes("Secrets were required, but not provided") || error.includes("No secrets provided") || error.includes("802-11-wireless-security.psk") || error.includes("password for") || (error.includes("password") && !error.includes("Connection activated") && !error.includes("successfully")) || (error.includes("Secrets") && !error.includes("Connection activated") && !error.includes("successfully")) || (error.includes("802.11") && !error.includes("Connection activated") && !error.includes("successfully"))) && !error.includes("Connection activated") && !error.includes("successfully");
    }

    function parseNetworkOutput(output: string): list<var> {
        if (!output || output.length === 0) {
            return [];
        }

        const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
        const rep = new RegExp("\\\\:", "g");
        const rep2 = new RegExp(PLACEHOLDER, "g");

        const allNetworks = output.trim().split("\n").filter(line => line && line.length > 0).map(n => {
            const net = n.replace(rep, PLACEHOLDER).split(":");
            return {
                active: net[0] === "yes",
                strength: parseInt(net[1] || "0", 10) || 0,
                frequency: parseInt(net[2] || "0", 10) || 0,
                ssid: (net[3]?.replace(rep2, ":") ?? "").trim(),
                bssid: (net[4]?.replace(rep2, ":") ?? "").trim(),
                security: (net[5] ?? "").trim()
            };
        }).filter(n => n.ssid && n.ssid.length > 0);

        return allNetworks;
    }

    function deduplicateNetworks(networks: list<var>): list<var> {
        if (!networks || networks.length === 0) {
            return [];
        }

        const networkMap = new Map();
        for (const network of networks) {
            const existing = networkMap.get(network.ssid);
            if (!existing) {
                networkMap.set(network.ssid, network);
            } else {
                if (network.active && !existing.active) {
                    networkMap.set(network.ssid, network);
                } else if (!network.active && !existing.active) {
                    if (network.strength > existing.strength) {
                        networkMap.set(network.ssid, network);
                    }
                }
            }
        }

        return Array.from(networkMap.values());
    }

    function isConnectionCommand(command: list<string>): bool {
        if (!command || command.length === 0) {
            return false;
        }

        return command.includes(root.nmcliCommandWifi) || command.includes(root.nmcliCommandConnection);
    }

    function parseDeviceStatusOutput(output: string, filterType: string): list<var> {
        if (!output || output.length === 0) {
            return [];
        }

        const interfaces = [];
        const lines = output.trim().split("\n");

        for (const line of lines) {
            const parts = terseFields(line);
            if (parts.length >= 2) {
                const deviceType = parts[1];
                let shouldInclude = false;

                if (filterType === root.deviceTypeWifi && deviceType === root.deviceTypeWifi) {
                    shouldInclude = true;
                } else if (filterType === root.deviceTypeEthernet && deviceType === root.deviceTypeEthernet) {
                    shouldInclude = true;
                } else if (filterType === "both" && (deviceType === root.deviceTypeWifi || deviceType === root.deviceTypeEthernet)) {
                    shouldInclude = true;
                }

                if (shouldInclude) {
                    interfaces.push({
                        device: parts[0] || "",
                        type: parts[1] || "",
                        state: parts[2] || "",
                        connection: parts[3] || ""
                    });
                }
            }
        }

        return interfaces;
    }

    function isConnectedState(state: string): bool {
        if (!state || state.length === 0) {
            return false;
        }

        return state === "100 (connected)" || state === "connected" || state.startsWith("connected");
    }

    function isConnectingState(state: string): bool {
        return !!state && state.startsWith("connecting");
    }

    function connectingSsid(): string {
        const iface = root.wirelessInterfaces.find(i => isConnectingState(i.state));
        return iface ? iface.connection : "";
    }

    // A secret goes through the input of nmcli, because every program can read command lines
    function executeCommand(args: list<string>, callback: var, secret: string): void {
        const proc = commandProc.createObject(root);
        proc.secret = secret ?? "";
        proc.stdinEnabled = proc.secret.length > 0;
        proc.cmdArgs = ["nmcli", ...args];
        proc.callback = callback;

        activeProcesses.push(proc);

        proc.processFinished.connect(() => {
            const index = activeProcesses.indexOf(proc);
            if (index >= 0) {
                activeProcesses.splice(index, 1);
            }
        });

        Qt.callLater(() => {
            proc.exec(proc.cmdArgs);
        });
    }

    function getDeviceStatus(callback: var): void {
        executeCommand(["-t", "-f", root.deviceStatusFields, root.nmcliCommandDevice, "status"], result => {
            if (callback)
                callback(result.output);
        });
    }

    function getWirelessInterfaces(callback: var): void {
        executeCommand(["-t", "-f", root.deviceStatusFields, root.nmcliCommandDevice, "status"], result => {
            const interfaces = parseDeviceStatusOutput(result.output, root.deviceTypeWifi);
            root.wirelessInterfaces = interfaces;
            if (callback)
                callback(interfaces);
        });
    }

    function applyEthernetStatusOutput(output: string, callback: var): void {
        const interfaces = parseDeviceStatusOutput(output, root.deviceTypeEthernet);
        const applyInterfaces = filtered => {
            const devices = filtered.map(iface => ({
                        interface: iface.device,
                        type: iface.type,
                        state: iface.state,
                        connection: iface.connection,
                        connected: isConnectedState(iface.state),
                        ipAddress: "",
                        gateway: "",
                        dns: [],
                        subnet: "",
                        macAddress: "",
                        speed: "",
                        cable: root.deviceInfo[iface.device]?.cable ?? iface.state !== "unavailable"
                    }));

            root.ethernetInterfaces = filtered;
            syncEthernetDevices(devices);
            if (callback)
                callback(filtered);
        };

        // Containers and virtual machines have cards of type "ethernet" too
        applyInterfaces(interfaces.filter(iface => !root.deviceInfo[iface.device]?.software));
    }

    function getEthernetInterfaces(callback: var): void {
        readDevices(() => {
            executeCommand(["-t", "-f", root.deviceStatusFields, root.nmcliCommandDevice, "status"], result => {
                applyEthernetStatusOutput(result.output, callback);
            });
        });
    }

    // Sync a list of ethernet devices to the existing device list. Same logic as getNetworks
    function syncEthernetDevices(devices: list<var>): void {
        const rDevices = root.ethernetDevices;

        const newMap = new Map();
        for (const d of devices)
            newMap.set(d.interface, d);

        for (let i = rDevices.length - 1; i >= 0; i--) {
            if (!newMap.has(rDevices[i].iface)) {
                const removed = rDevices.splice(i, 1)[0];
                removed.destroy();
            }
        }

        const existingMap = new Map();
        for (const rd of rDevices)
            existingMap.set(rd.iface, rd);

        for (const [iface, data] of newMap) {
            const match = existingMap.get(iface);
            if (match) {
                const prev = match.lastIpcObject;
                if (prev.state !== data.state || prev.connection !== data.connection
                    || prev.connected !== data.connected || prev.cable !== data.cable) {
                    match.lastIpcObject = data;
                }
            } else {
                rDevices.push(ethComp.createObject(root, {
                    lastIpcObject: data
                }));
            }
        }
    }

    function connectEthernet(connectionName: string, interfaceName: string, callback: var): void {
        if (connectionName && connectionName.length > 0) {
            executeCommand([root.nmcliCommandConnection, "up", connectionName], result => {
                if (result.success) {
                    Qt.callLater(() => {
                        getEthernetInterfaces(() => {});
                        if (interfaceName && interfaceName.length > 0) {
                            Qt.callLater(() => {
                                getEthernetDeviceDetails(interfaceName, () => {});
                            }, 1000);
                        }
                    }, 500);
                }
                if (callback)
                    callback(result);
            });
        } else if (interfaceName && interfaceName.length > 0) {
            executeCommand([root.nmcliCommandDevice, "connect", interfaceName], result => {
                if (result.success) {
                    Qt.callLater(() => {
                        getEthernetInterfaces(() => {});
                        Qt.callLater(() => {
                            getEthernetDeviceDetails(interfaceName, () => {});
                        }, 1000);
                    }, 500);
                }
                if (callback)
                    callback(result);
            });
        } else {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No connection name or interface specified",
                    exitCode: -1
                });
        }
    }

    function disconnectEthernet(connectionName: string, callback: var): void {
        if (!connectionName || connectionName.length === 0) {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No connection name specified",
                    exitCode: -1
                });
            return;
        }

        executeCommand([root.nmcliCommandConnection, "down", connectionName], result => {
            if (result.success) {
                root.ethernetDeviceDetails = null;
                Qt.callLater(() => {
                    getEthernetInterfaces(() => {});
                }, 500);
            }
            if (callback)
                callback(result);
        });
    }

    function getAllInterfaces(callback: var): void {
        executeCommand(["-t", "-f", root.deviceStatusFields, root.nmcliCommandDevice, "status"], result => {
            const interfaces = parseDeviceStatusOutput(result.output, "both");
            if (callback)
                callback(interfaces);
        });
    }

    function isInterfaceConnected(interfaceName: string, callback: var): void {
        executeCommand([root.nmcliCommandDevice, "status"], result => {
            const lines = result.output.trim().split("\n");
            for (const line of lines) {
                const parts = line.split(/\s+/);
                if (parts.length >= 3 && parts[0] === interfaceName) {
                    const connected = isConnectedState(parts[2]);
                    if (callback)
                        callback(connected);
                    return;
                }
            }
            if (callback)
                callback(false);
        });
    }

    function connectToNetworkWithPasswordCheck(ssid: string, isSecure: bool, callback: var, bssid: string): void {
        if (isSecure) {
            const hasBssid = bssid !== undefined && bssid !== null && bssid.length > 0;
            connectWireless(ssid, "", bssid, result => {
                if (result.success) {
                    if (callback)
                        callback({
                            success: true,
                            usedSavedPassword: true,
                            output: result.output,
                            error: "",
                            exitCode: 0
                        });
                } else if (result.needsPassword) {
                    if (callback)
                        callback({
                            success: false,
                            needsPassword: true,
                            output: result.output,
                            error: result.error,
                            exitCode: result.exitCode
                        });
                } else {
                    if (callback)
                        callback(result);
                }
            });
        } else {
            connectWireless(ssid, "", bssid, callback);
        }
    }

    function connectToNetwork(ssid: string, password: string, bssid: string, callback: var): void {
        connectWireless(ssid, password, bssid, callback);
    }

    function connectWireless(ssid: string, password: string, bssid: string, callback: var, retryCount: int): void {
        const hasBssid = bssid !== undefined && bssid !== null && bssid.length > 0;
        const retries = retryCount !== undefined ? retryCount : 0;
        const maxRetries = 2;

        if (password && password.length > 0) {
            joinWifi(ssid, password, callback);
            return;
        }

        if (callback) {
            root.pendingConnection = {
                ssid: ssid,
                bssid: hasBssid ? bssid : "",
                callback: callback,
                retryCount: retries
            };
            connectionCheckTimer.start();
            immediateCheckTimer.checkCount = 0;
            immediateCheckTimer.start();
        }

        const cmd = [root.nmcliCommandDevice, root.nmcliCommandWifi, "connect", ssid];
        executeCommand(cmd, result => {
            if (result.needsPassword && callback) {
                if (callback)
                    callback(result);
                return;
            }

            if (!result.success && root.pendingConnection && retries < maxRetries) {
                console.warn(lc, "Connection failed, retrying... (attempt " + (retries + 1) + "/" + maxRetries + ")");
                Qt.callLater(() => {
                    connectWireless(ssid, password, bssid, callback, retries + 1);
                }, 1000);
            } else if (!result.success && root.pendingConnection) {} else if (result.success && callback) {} else if (!result.success && !root.pendingConnection) {
                if (callback)
                    callback(result);
            }
        });
    }

    // Joins a network and answers when it is over, not after a fixed time. Without a password
    // it uses the saved one. result.kind says what went wrong, see failureKind.
    function joinWifi(ssid: string, password: string, callback: var): void {
        const isKnown = p => p.ssid === ssid;
        const wasKnown = root.savedProfiles.some(isKnown);
        const hasPassword = !!password && password.length > 0;
        const since = Date.now() / 1000 - 1;
        root.joiningSsid = ssid;
        executeCommand([...(hasPassword ? ["--ask"] : []), "--wait", "45", root.nmcliCommandDevice, root.nmcliCommandWifi, "connect", ssid], result => {
            const answer = {
                success: result.success,
                // The output repeats the length of the password: it stays here
                output: "",
                error: result.success ? "" : result.error,
                exitCode: result.exitCode,
                kind: result.success ? "" : failureKind(`${result.error}\n${result.output}`),
                needsPassword: false
            };
            const finish = () => {
                answer.needsPassword = answer.kind === "password";
                loadSavedConnections(() => {
                    const profile = root.savedProfiles.find(isKnown);
                    answer.uuid = profile?.uuid ?? "";
                    // nmcli leaves a profile behind. With a wrong password it goes; else it keeps the
                    // password for a repair or another try, but does not try by itself
                    if (!result.success && !wasKnown && profile) {
                        if (["password", "enterprise", "range"].includes(answer.kind)) {
                            executeCommand([root.nmcliCommandConnection, "delete", "uuid", profile.uuid], () => loadSavedConnections(() => {}));
                        } else {
                            root.unfinished = [...root.unfinished, profile.uuid];
                            modifyProfile(profile.uuid, "connection.autoconnect", "no", null);
                        }
                    } else if (result.success && profile && root.unfinished.includes(profile.uuid)) {
                        root.unfinished = root.unfinished.filter(u => u !== profile.uuid);
                        modifyProfile(profile.uuid, "connection.autoconnect", "yes", null);
                    }
                    if (callback)
                        callback(answer);
                });
                refreshOnConnectionChange();
                if (root.joiningSsid === ssid)
                    root.joiningSsid = "";
            };
            // The journal knows more than nmcli says; without it the word of nmcli stays
            if (["other", "timeout", "password", "range"].includes(answer.kind))
                NetworkSignIn.explain(since, parseInt(/\((\d+)\)/.exec(result.error)?.[1] ?? "0", 10), kind => {
                    if (!["other", "python", "service"].includes(kind))
                        answer.kind = kind;
                    finish();
                });
            else
                finish();
        }, password);
    }

    function activateConnection(connectionName: string, callback: var, password: string): void {
        const ask = password && password.length > 0 ? ["--ask"] : [];
        executeCommand([...ask, "--wait", "45", root.nmcliCommandConnection, "up", connectionName], result => {
            if (ask.length > 0) {
                // The question comes on the output, together with the length of the password
                if (!result.success && failureKind(result.output) === "password")
                    result.error = "No secrets provided";
                result.output = "";
            }
            if (callback)
                callback(result);
        }, password);
    }

    function loadSavedConnections(callback: var): void {
        executeCommand(["-t", "-f", "UUID,TYPE,NAME,ACTIVE", root.nmcliCommandConnection, "show"], result => {
            const rows = result.success ? result.output.trim().split("\n").filter(l => l.length > 0).map(terseFields) : [];
            const uuids = rows.filter(r => r[1] === root.connectionTypeWireless || r[1] === "802-3-ethernet").map(r => r[0]);
            root.savedConnections = rows.map(r => r[2]);
            root.dialProfiles = rows.filter(r => ["vpn", "wireguard", "gsm", "cdma", "pppoe"].includes(r[1])).map(r => ({
                        uuid: r[0],
                        type: r[1],
                        name: r[2],
                        active: r[3] === "yes"
                    }));
            if (uuids.length === 0) {
                applySavedProfiles([]);
                callback?.([]);
                return;
            }
            const fields = `connection.id,connection.uuid,connection.autoconnect,connection.metered,${root.wirelessSsidField},${root.securityKeyMgmt}`;
            executeCommand(["-t", "-f", fields, root.nmcliCommandConnection, "show", ...uuids], shown => {
                // Fails as a whole when one was deleted meanwhile; the rest is printed all the same
                applySavedProfiles(terseBlocks(shown.output).filter(b => b["connection.uuid"]).map(b => ({
                            uuid: b["connection.uuid"],
                            name: b["connection.id"] ?? "",
                            ssid: b[root.wirelessSsidField] ?? "",
                            security: b[root.securityKeyMgmt] ?? "",
                            autoconnect: b["connection.autoconnect"] !== "no",
                            metered: b["connection.metered"] ?? "unknown"
                        })));
                callback?.(root.savedConnectionSsids);
            });
        });
    }

    function applySavedProfiles(profiles: list<var>): void {
        const wifi = profiles.filter(p => p.ssid.length > 0 && p.name !== root.hotspotName);
        const security = {};
        for (const p of wifi)
            security[p.ssid.toLowerCase()] = p.security;
        root.savedProfiles = profiles;
        root.savedConnectionSecurity = security;
        root.savedConnectionSsids = wifi.map(p => p.ssid).filter((ssid, i, all) => all.findIndex(o => o.toLowerCase() === ssid.toLowerCase()) === i);
    }

    // The newest saved profile of a network, or null
    function savedProfile(ssid: string): var {
        return root.savedProfiles.find(p => p.ssid.length > 0 && p.ssid === ssid && p.name !== root.hotspotName) ?? null;
    }

    // key: a name of nmcli, such as connection.autoconnect
    function modifyProfile(uuid: string, key: string, value: string, callback: var): void {
        executeCommand([root.nmcliCommandConnection, "modify", "uuid", uuid, key, value], result => {
            loadSavedConnections(() => {});
            callback?.(result);
        });
    }

    function securityLabel(keyMgmt: string): string {
        switch ((keyMgmt || "").trim().toLowerCase()) {
        case "":
        case "none":
            return Tr.trCtx("Open", "wifi security type");
        case "sae":
            return "WPA3";
        case "wpa-psk":
            return "WPA2";
        case "wpa-eap":
        case "wpa-eap-suite-b-192":
            return Tr.tr("Enterprise");
        case "owe":
            return Tr.tr("Enhanced Open");
        case "ieee8021x":
            return "802.1X";
        default:
            return keyMgmt.trim();
        }
    }

    // Cached security label for a saved SSID, or "" if unknown (e.g. not loaded).
    function savedSecurityFor(ssid: string): string {
        if (!ssid || ssid.length === 0)
            return "";
        return root.savedConnectionSecurity[ssid.toLowerCase().trim()] || "";
    }

    function hasSavedProfile(ssid: string): bool {
        if (!ssid || ssid.length === 0) {
            return false;
        }
        const ssidLower = ssid.toLowerCase().trim();

        if (root.active && root.active.ssid) {
            const activeSsidLower = root.active.ssid.toLowerCase().trim();
            if (activeSsidLower === ssidLower) {
                return true;
            }
        }

        const hasSsid = root.savedConnectionSsids.some(savedSsid => savedSsid && savedSsid.toLowerCase().trim() === ssidLower);

        if (hasSsid) {
            return true;
        }

        const hasConnectionName = root.savedConnections.some(connName => connName && connName.toLowerCase().trim() === ssidLower);

        return hasConnectionName;
    }

    // Adds and connects to a network by its name. When hidden is true the profile gets
    // 802-11-wireless.hidden=yes, so that NetworkManager actively looks for it.
    // security: none, sae (WPA3 only) or anything else for WPA2. Older profiles of the same
    // network go only when the new one works; one that does not work is not kept.
    function addHiddenNetwork(ssid: string, password: string, security: string, hidden: bool, callback: var): void {
        if (!ssid || ssid.length === 0) {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No SSID specified",
                    exitCode: -1
                });
            return;
        }

        const isSecure = !!security && security !== "none";
        const cmd = [root.nmcliCommandConnection, "add", root.connectionParamType, root.deviceTypeWifi, root.connectionParamConName, ssid, root.connectionParamIfname, "*", root.connectionParamSsid, ssid, root.connectionParamHidden, hidden ? "yes" : "no"];
        if (isSecure)
            cmd.push(root.securityKeyMgmt, security === "sae" ? "sae" : root.keyMgmtWpaPsk);

        executeCommand(cmd, added => {
            const uuid = /\(([0-9a-f-]{36})\)/.exec(added.output)?.[1] ?? "";
            if (!added.success || uuid.length === 0) {
                added.kind = failureKind(added.error);
                callback?.(added);
                return;
            }
            root.joiningSsid = ssid;
            activateConnection(uuid, result => {
                if (root.joiningSsid === ssid)
                    root.joiningSsid = "";
                result.kind = result.success ? "" : failureKind(result.error);
                result.needsPassword = result.kind === "password";
                loadSavedConnections(() => {
                    const old = result.success ? root.savedProfiles.filter(p => p.ssid === ssid && p.uuid !== uuid).map(p => p.uuid) : [uuid];
                    for (const u of old)
                        executeCommand([root.nmcliCommandConnection, "delete", "uuid", u], () => loadSavedConnections(() => {}));
                    callback?.(result);
                });
            }, isSecure ? password : "");
        });
    }

    // Reads whether a saved connection auto-connects.
    function getAutoconnect(connectionName: string, callback: var): void {
        if (!connectionName || connectionName.length === 0) {
            if (callback)
                callback(true);
            return;
        }
        executeCommand(["-t", "-f", "connection.autoconnect", root.nmcliCommandConnection, "show", connectionName], result => {
            let auto = true;
            if (result.success) {
                const line = result.output.trim();
                const idx = line.indexOf(":");
                if (idx >= 0)
                    auto = line.slice(idx + 1).trim() !== "no";
            }
            if (callback)
                callback(auto);
        });
    }

    // Toggles auto-connect for a saved connection. When turned OFF, also makes
    // NetworkManager ask for the password on the next manual connect instead of
    // silently reusing the stored one (psk-flags 2 = "not saved, always ask");
    // turning it back ON restores psk-flags 0 so the next password is saved.
    function setAutoconnect(connectionName: string, enabled: bool, callback: var): void {
        if (!connectionName || connectionName.length === 0) {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No connection specified",
                    exitCode: -1
                });
            return;
        }

        let cmd = [root.nmcliCommandConnection, "modify", connectionName, "connection.autoconnect", enabled ? "yes" : "no"];

        if (enabled) {
            cmd.push("802-11-wireless-security.psk-flags", "0");
        } else {
            cmd.push("802-11-wireless-security.psk-flags", "2");
            cmd.push("802-11-wireless-security.psk", "");
        }

        executeCommand(cmd, result => {
            // For open networks the security fields don't exist; nmcli then
            // errors. Retry with just the autoconnect change so it still works.
            if (!result.success && result.error && (result.error.includes("802-11-wireless-security") || result.error.includes("is not a valid property") || result.error.includes("Error: invalid"))) {
                executeCommand([root.nmcliCommandConnection, "modify", connectionName, "connection.autoconnect", enabled ? "yes" : "no"], retryResult => {
                    if (callback)
                        callback(retryResult);
                });
                return;
            }
            if (callback)
                callback(result);
        });
    }

    function forgetNetwork(ssid: string, callback: var): void {
        if (!ssid || ssid.length === 0) {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No SSID specified",
                    exitCode: -1
                });
            return;
        }

        const uuids = root.savedProfiles.filter(p => p.ssid === ssid).map(p => p.uuid);
        const which = uuids.length > 0 ? ["uuid", ...uuids.join(" uuid ").split(" ")] : [ssid];

        executeCommand([root.nmcliCommandConnection, "delete", ...which], result => {
            loadSavedConnections(() => {});
            if (callback)
                callback(result);
        });
    }

    function disconnect(interfaceName: string, callback: var): void {
        if (interfaceName && interfaceName.length > 0) {
            executeCommand([root.nmcliCommandDevice, "disconnect", interfaceName], result => {
                if (callback)
                    callback(result.success ? result.output : "");
            });
        } else {
            executeCommand([root.nmcliCommandDevice, "disconnect", root.deviceTypeWifi], result => {
                if (callback)
                    callback(result.success ? result.output : "");
            });
        }
    }

    function disconnectFromNetwork(): void {
        if (active && active.ssid) {
            executeCommand([root.nmcliCommandConnection, "down", ...(savedProfile(active.ssid) ? ["uuid", savedProfile(active.ssid).uuid] : [active.ssid])], result => {
                if (result.success) {
                    getNetworks(() => {});
                }
            });
        } else {
            executeCommand([root.nmcliCommandDevice, "disconnect", root.deviceTypeWifi], result => {
                if (result.success) {
                    getNetworks(() => {});
                }
            });
        }
    }

    function getDeviceDetails(interfaceName: string, callback: var): void {
        executeCommand([root.nmcliCommandDevice, "show", interfaceName], result => {
            if (callback)
                callback(result.output);
        });
    }

    // Reads the state of NetworkManager and of every card
    function readDevices(callback: var): void {
        executeCommand(["-t", "-f", "RUNNING,CONNECTIVITY,WIFI-HW,WIFI", "general", "status"], general => {
            const state = terseFields(general.output.trim());
            root.serviceRunning = general.exitCode !== 8;
            root.connectivity = root.serviceRunning ? (state[1] || "unknown") : "unknown";
            if (state.length >= 4) {
                root.wifiHardwareEnabled = state[2] !== "disabled";
                root.wifiEnabled = state[3] === "enabled";
            }
            executeCommand(["-t", "-f", "GENERAL,CAPABILITIES,WIFI-PROPERTIES,WIRED-PROPERTIES,IP4,IP6", root.nmcliCommandDevice, "show"], result => {
                const info = {};
                const nextWifi = [];
                const nextEth = [];
                let wifiDetails = null;
                let ethDetails = null;
                const cleanField = v => (!v || v === "--") ? "" : v;

                for (const b of terseBlocks(result.output)) {
                    const devName = b["GENERAL.DEVICE"] ?? "";
                    if (!devName)
                        continue;
                    const list = start => Object.keys(b).filter(k => k.startsWith(start)).map(k => b[k]);
                    const [ip, prefix] = (list("IP4.ADDRESS")[0] ?? "").split("/");
                    const rawState = b["GENERAL.STATE"] ?? "";
                    const stateNum = parseInt(rawState || "0", 10) || 0;
                    const devType = b["GENERAL.TYPE"] ?? "";
                    const conn = cleanField(b["GENERAL.CONNECTION"]);
                    const uuid = cleanField(b["GENERAL.CON-UUID"]);
                    const mac = cleanField(b["GENERAL.HWADDR"]);
                    const gateway = cleanField(b["IP4.GATEWAY"]);
                    const dns = list("IP4.DNS").filter(d => d && d !== "--");
                    const subnet = prefix ? cidrToSubnetMask(prefix) : "";
                    const software = b["GENERAL.IS-SOFTWARE"] === "yes";
                    const cable = b["WIRED-PROPERTIES.CARRIER"] === "on";

                    info[devName] = {
                        type: devType,
                        state: stateNum,
                        connection: conn,
                        uuid: uuid,
                        mac: mac,
                        metered: (b["GENERAL.METERED"] ?? "").startsWith("yes"),
                        software: software,
                        ap: b["WIFI-PROPERTIES.AP"] === "yes",
                        cable: cable,
                        speed: parseInt(b["CAPABILITIES.SPEED"] ?? "0", 10) || 0,
                        // The lowest number carries the traffic; -1: no way out
                        metric: Math.min(...[...list("IP4.ROUTE"), ...list("IP6.ROUTE")].filter(r => /dst = (0\.0\.0\.0|::)\/0/.test(r)).map(r => parseInt(/mt = (\d+)/.exec(r)?.[1] ?? "9999", 10)), 100000),
                        ipAddress: ip ?? "",
                        prefix: prefix ?? "",
                        subnet: subnet,
                        gateway: gateway,
                        dns: dns,
                        ipv6: (list("IP6.ADDRESS")[0] ?? "").split("/")[0]
                    };

                    const stateWord = rawState.replace(/^\d+\s*\((.*)\)$/, "$1") || rawState;
                    if (devType === root.deviceTypeWifi) {
                        nextWifi.push({ device: devName, type: devType, state: stateWord, connection: conn });
                        if (!wifiDetails && stateNum === 100)
                            wifiDetails = { ipAddress: ip ?? "", gateway: gateway, dns: dns, subnet: subnet, macAddress: mac, speed: "" };
                    } else if (devType === root.deviceTypeEthernet && !software) {
                        nextEth.push({ device: devName, type: devType, state: stateWord, connection: conn });
                        if (!ethDetails && stateNum === 100)
                            ethDetails = { ipAddress: ip ?? "", gateway: gateway, dns: dns, subnet: subnet, macAddress: mac, speed: "" };
                    }
                }
                if (JSON.stringify(info) !== JSON.stringify(root.deviceInfo))
                    root.deviceInfo = info;
                if (JSON.stringify(nextWifi) !== JSON.stringify(root.wirelessInterfaces))
                    root.wirelessInterfaces = nextWifi;
                if (JSON.stringify(wifiDetails) !== JSON.stringify(root.wirelessDeviceDetails))
                    root.wirelessDeviceDetails = wifiDetails;
                if (JSON.stringify(nextEth) !== JSON.stringify(root.ethernetInterfaces))
                    root.ethernetInterfaces = nextEth;
                if (JSON.stringify(ethDetails) !== JSON.stringify(root.ethernetDeviceDetails))
                    root.ethernetDeviceDetails = ethDetails;
                syncEthernetDevices(nextEth.map(iface => ({
                    interface: iface.device,
                    type: iface.type,
                    state: iface.state,
                    connection: iface.connection,
                    connected: isConnectedState(iface.state),
                    ipAddress: "",
                    gateway: "",
                    dns: [],
                    subnet: "",
                    macAddress: "",
                    speed: "",
                    cable: info[iface.device]?.cable ?? iface.state !== "unavailable"
                })));

                // What carries the traffic: the one with the first way out; if none says so the cable, then Wi-Fi, then a phone or modem
                const cards = Object.keys(info).filter(k => info[k].state === 100 && !info[k].software && info[k].connection !== root.hotspotName);
                cards.sort((a, b) => info[a].metric - info[b].metric);
                const first = cards.find(k => info[k].metric < 100000);
                const used = first ?? [root.deviceTypeEthernet, root.deviceTypeWifi, "gsm", "bt"].map(t => cards.find(k => info[k].type === t)).find(k => k) ?? "";
                root.isConnected = used !== "";
                root.activeInterface = used;
                root.activeConnection = info[used]?.connection ?? "";
                callback?.();
            });
        });
    }

    function refreshStatus(callback: var): void {
        readDevices(() => callback?.({
                    connected: root.isConnected,
                    interface: root.activeInterface,
                    connection: root.activeConnection
                }));
    }

    function bringInterfaceUp(interfaceName: string, callback: var): void {
        if (interfaceName && interfaceName.length > 0) {
            executeCommand([root.nmcliCommandDevice, "connect", interfaceName], result => {
                if (callback) {
                    callback(result);
                }
            });
        } else {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No interface specified",
                    exitCode: -1
                });
        }
    }

    function bringInterfaceDown(interfaceName: string, callback: var): void {
        if (interfaceName && interfaceName.length > 0) {
            executeCommand([root.nmcliCommandDevice, "disconnect", interfaceName], result => {
                if (callback) {
                    callback(result);
                }
            });
        } else {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No interface specified",
                    exitCode: -1
                });
        }
    }

    function scanWirelessNetworks(interfaceName: string, callback: var): void {
        let cmd = [root.nmcliCommandDevice, root.nmcliCommandWifi, "rescan"];
        if (interfaceName && interfaceName.length > 0) {
            cmd.push(root.connectionParamIfname, interfaceName);
        }
        executeCommand(cmd, result => {
            if (callback) {
                callback(result);
            }
        });
    }

    function rescanWifi(): void {
        rescanProc.running = true;
    }

    function enableWifi(enabled: bool, callback: var): void {
        const cmd = enabled ? "on" : "off";
        executeCommand([root.nmcliCommandRadio, root.nmcliCommandWifi, cmd], result => {
            if (result.success) {
                getWifiStatus(status => {
                    root.wifiEnabled = status;
                    if (callback)
                        callback(result);
                });
            } else {
                if (callback)
                    callback(result);
            }
        });
    }

    function toggleWifi(callback: var): void {
        const newState = !root.wifiEnabled;
        enableWifi(newState, callback);
    }

    function getWifiStatus(callback: var): void {
        executeCommand([root.nmcliCommandRadio, root.nmcliCommandWifi], result => {
            if (result.success) {
                const enabled = result.output.trim() === "enabled";
                root.wifiEnabled = enabled;
                if (callback)
                    callback(enabled);
            } else {
                if (callback)
                    callback(root.wifiEnabled);
            }
        });
    }

    function findNetwork(ssid: string): var {
        return networks.find(n => n.ssid === ssid) ?? null;
    }

    function getNetworks(callback: var): void {
        // Without a scan, which would hold the answer back for seconds; rescanWifi does that
        executeCommand(["-g", root.networkDetailFields, "device", "wifi", "list", "--rescan", "no"], result => {
            // Without an adapter or the service there are none; the old ones must not stay
            const allNetworks = parseNetworkOutput(result.success ? result.output : "");
            const own = Object.values(root.deviceInfo).some(d => d.connection === root.hotspotName) ? root.savedProfiles.find(p => p.name === root.hotspotName)?.ssid : undefined;
            const networks = deduplicateNetworks(allNetworks.filter(n => n.ssid !== own));
            const rNetworks = root.networks;

            const newMap = new Map();
            for (const n of networks)
                newMap.set(`${n.frequency}:${n.ssid}:${n.bssid}`, n);

            for (let i = rNetworks.length - 1; i >= 0; i--) {
                const rn = rNetworks[i];
                const key = `${rn.frequency}:${rn.ssid}:${rn.bssid}`;
                if (!newMap.has(key)) {
                    rNetworks.splice(i, 1);
                    rn.destroy();
                }
            }

            const existingMap = new Map();
            for (const rn of rNetworks)
                existingMap.set(`${rn.frequency}:${rn.ssid}:${rn.bssid}`, rn);

            for (const [key, network] of newMap) {
                const match = existingMap.get(key);
                if (match) {
                    const prev = match.lastIpcObject;
                    if (prev.active !== network.active || prev.strength !== network.strength
                        || prev.frequency !== network.frequency || prev.ssid !== network.ssid
                        || prev.bssid !== network.bssid || prev.security !== network.security) {
                        match.lastIpcObject = network;
                    }
                } else {
                    rNetworks.push(apComp.createObject(root, {
                        lastIpcObject: network
                    }));
                }
            }

            if (callback)
                callback(root.networks);
            checkPendingConnection();
        });
    }

    function getWirelessSSIDs(interfaceName: string, callback: var): void {
        let cmd = ["-t", "-f", root.networkListFields, root.nmcliCommandDevice, root.nmcliCommandWifi, "list"];
        if (interfaceName && interfaceName.length > 0) {
            cmd.push(root.connectionParamIfname, interfaceName);
        }
        executeCommand(cmd, result => {
            if (!result.success) {
                if (callback)
                    callback([]);
                return;
            }

            const ssids = [];
            const lines = result.output.trim().split("\n");
            const seenSSIDs = new Set();

            for (const line of lines) {
                if (!line || line.length === 0)
                    continue;

                const parts = line.split(":");
                if (parts.length >= 1) {
                    const ssid = parts[0].trim();
                    if (ssid && ssid.length > 0 && !seenSSIDs.has(ssid)) {
                        seenSSIDs.add(ssid);
                        const signalStr = parts.length >= 2 ? parts[1].trim() : "";
                        const signal = signalStr ? parseInt(signalStr, 10) : 0;
                        const security = parts.length >= 3 ? parts[2].trim() : "";
                        ssids.push({
                            ssid: ssid,
                            signal: signalStr,
                            signalValue: isNaN(signal) ? 0 : signal,
                            security: security
                        });
                    }
                }
            }

            ssids.sort((a, b) => {
                return b.signalValue - a.signalValue;
            });

            if (callback)
                callback(ssids);
        });
    }

    function handlePasswordRequired(proc: var, error: string, output: string, exitCode: int): bool {
        if (!proc || !error || error.length === 0) {
            return false;
        }

        if (!isConnectionCommand(proc.cmdArgs) || !root.pendingConnection || !root.pendingConnection.callback) {
            return false;
        }

        const needsPassword = detectPasswordRequired(error);

        if (needsPassword && !proc.callbackCalled && root.pendingConnection) {
            connectionCheckTimer.stop();
            immediateCheckTimer.stop();
            immediateCheckTimer.checkCount = 0;
            const pending = root.pendingConnection;
            root.pendingConnection = null;
            proc.callbackCalled = true;
            const result = {
                success: false,
                output: output || "",
                error: error,
                exitCode: exitCode,
                needsPassword: true
            };
            if (pending.callback) {
                pending.callback(result);
            }
            if (proc.callback && proc.callback !== pending.callback) {
                proc.callback(result);
            }
            return true;
        }

        return false;
    }

    function checkPendingConnection(): void {
        if (root.pendingConnection) {
            Qt.callLater(() => {
                const connected = root.active && root.active.ssid === root.pendingConnection.ssid;
                if (connected) {
                    connectionCheckTimer.stop();
                    immediateCheckTimer.stop();
                    immediateCheckTimer.checkCount = 0;
                    if (root.pendingConnection.callback) {
                        root.pendingConnection.callback({
                            success: true,
                            output: "Connected",
                            error: "",
                            exitCode: 0
                        });
                    }
                    root.pendingConnection = null;
                } else {
                    if (!immediateCheckTimer.running) {
                        immediateCheckTimer.start();
                    }
                }
            });
        }
    }

    function cidrToSubnetMask(cidr: string): string {
        const cidrNum = parseInt(cidr, 10);
        if (isNaN(cidrNum) || cidrNum < 0 || cidrNum > 32) {
            return "";
        }

        const mask = (0xffffffff << (32 - cidrNum)) >>> 0;
        const octet1 = (mask >>> 24) & 0xff;
        const octet2 = (mask >>> 16) & 0xff;
        const octet3 = (mask >>> 8) & 0xff;
        const octet4 = mask & 0xff;

        return `${octet1}.${octet2}.${octet3}.${octet4}`;
    }

    function getWirelessDeviceDetails(interfaceName: string, callback: var): void {
        if (!interfaceName || interfaceName.length === 0) {
            const activeInterface = root.wirelessInterfaces.find(iface => {
                return isConnectedState(iface.state);
            });
            if (activeInterface && activeInterface.device) {
                interfaceName = activeInterface.device;
            } else {
                if (callback)
                    callback(null);
                return;
            }
        }

        executeCommand(["device", "show", interfaceName], result => {
            if (!result.success || !result.output) {
                root.wirelessDeviceDetails = null;
                if (callback)
                    callback(null);
                return;
            }

            const details = parseDeviceDetails(result.output, false);
            root.wirelessDeviceDetails = details;
            if (callback)
                callback(details);
        });
    }

    // Reads the IPv4 configuration (method, address, gateway, DNS, autoconnect)
    // of a connection profile for the ethernet detail page.
    function getIpv4Config(connectionName: string, callback: var): void {
        if (!connectionName || connectionName.length === 0) {
            if (callback)
                callback(null);
            return;
        }

        executeCommand(["-t", "-f", "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns,connection.autoconnect", root.nmcliCommandConnection, "show", connectionName], result => {
            if (!result.success) {
                if (callback)
                    callback(null);
                return;
            }

            const cfg = {
                method: "auto",
                address: "",
                gateway: "",
                dns: "",
                ignoreAutoDns: false,
                autoconnect: true
            };

            const lines = result.output.trim().split("\n");
            for (const line of lines) {
                const idx = line.indexOf(":");
                if (idx < 0)
                    continue;
                const key = line.slice(0, idx).trim();
                const value = line.slice(idx + 1).trim();

                if (key === "ipv4.ignore-auto-dns")
                    cfg.ignoreAutoDns = value === "yes";
                else if (key === "connection.autoconnect")
                    cfg.autoconnect = value !== "no";

                if (value === "" || value === "--")
                    continue;

                if (key === "ipv4.method")
                    cfg.method = value;
                else if (key === "ipv4.addresses")
                    cfg.address = value.split(",")[0].trim();
                else if (key === "ipv4.gateway")
                    cfg.gateway = value;
                else if (key === "ipv4.dns")
                    cfg.dns = value.replace(/;\s*$/, "").split(/[;,]/).map(d => d.trim()).filter(d => d.length > 0).join(", ");
            }

            // Distinguish "automatic + custom DNS only" from plain DHCP.
            if (cfg.method === "auto" && cfg.ignoreAutoDns)
                cfg.method = "auto-dns";

            if (callback)
                callback(cfg);
        });
    }

    // Writes an IPv4 configuration to a connection profile and reactivates it so
    // the change takes effect immediately.
    function setIpv4Config(connectionName: string, config: var, callback: var): void {
        if (!connectionName || connectionName.length === 0) {
            if (callback)
                callback({
                    success: false,
                    output: "",
                    error: "No connection specified",
                    exitCode: -1
                });
            return;
        }

        const dnsList = (config.dns ?? "").split(",").map(d => d.trim()).filter(d => d.length > 0).join(" ");
        let cmd = [root.nmcliCommandConnection, "modify", connectionName];

        if (config.method === "manual") {
            cmd.push("ipv4.method", "manual");
            cmd.push("ipv4.addresses", config.address ?? "");
            cmd.push("ipv4.gateway", config.gateway ?? "");
            cmd.push("ipv4.dns", dnsList);
            cmd.push("ipv4.ignore-auto-dns", "yes");
        } else if (config.method === "auto-dns") {
            // DHCP addressing, custom DNS only.
            cmd.push("ipv4.method", "auto");
            cmd.push("ipv4.addresses", "");
            cmd.push("ipv4.gateway", "");
            cmd.push("ipv4.dns", dnsList);
            cmd.push("ipv4.ignore-auto-dns", "yes");
        } else {
            // Full DHCP: clear manual fields and re-enable auto DNS.
            cmd.push("ipv4.method", "auto");
            cmd.push("ipv4.addresses", "");
            cmd.push("ipv4.gateway", "");
            cmd.push("ipv4.dns", "");
            cmd.push("ipv4.ignore-auto-dns", "no");
        }

        executeCommand(cmd, result => {
            if (!result.success) {
                if (callback)
                    callback(result);
                return;
            }
            // Reactivate so changes take effect immediately.
            executeCommand([root.nmcliCommandConnection, "up", connectionName], upResult => {
                Qt.callLater(() => {
                    refreshOnConnectionChange();
                });
                if (callback)
                    callback(upResult);
            });
        });
    }

    // Reads cumulative since-boot byte counters from sysfs for an interface and
    // returns a human-readable total via the callback.
    // Reads the negotiated link speed (Mbit/s) from sysfs and stores a
    // human-readable form in ethernetSpeed. nmcli `device show` doesn't expose
    // link speed, so sysfs is the root-free source.
    function getEthernetSpeed(interfaceName: string): void {
        if (!interfaceName || interfaceName.length === 0) {
            root.ethernetSpeed = "";
            return;
        }
        speedProc.command = ["sh", "-c", `cat /sys/class/net/${interfaceName}/speed 2>/dev/null`];
        speedProc.running = true;
    }

    function getEthernetDataUsage(interfaceName: string, callback: var): void {
        if (!interfaceName || interfaceName.length === 0) {
            if (callback)
                callback("");
            return;
        }
        dataUsageProc.iface = interfaceName;
        dataUsageProc.cb = callback;
        dataUsageProc.command = ["sh", "-c", `cat /sys/class/net/${interfaceName}/statistics/rx_bytes /sys/class/net/${interfaceName}/statistics/tx_bytes 2>/dev/null`];
        dataUsageProc.running = true;
    }

    function getEthernetDeviceDetails(interfaceName: string, callback: var): void {
        if (!interfaceName || interfaceName.length === 0) {
            const activeInterface = root.ethernetInterfaces.find(iface => {
                return isConnectedState(iface.state);
            });
            if (activeInterface && activeInterface.device) {
                interfaceName = activeInterface.device;
            } else {
                if (callback)
                    callback(null);
                return;
            }
        }

        executeCommand(["device", "show", interfaceName], result => {
            if (!result.success || !result.output) {
                // Transient failure (e.g. nmcli busy during a toggle). Keep the
                // previous details so dependent UI (gateway, IP/DNS) doesn't
                // blink out and back.
                if (callback)
                    callback(root.ethernetDeviceDetails);
                return;
            }

            const details = parseDeviceDetails(result.output, true);
            root.ethernetDeviceDetails = details;
            if (callback)
                callback(details);
        });
    }

    function parseDeviceDetails(output: string, isEthernet: bool): var {
        const details = {
            ipAddress: "",
            gateway: "",
            dns: [],
            subnet: "",
            macAddress: "",
            speed: ""
        };

        if (!output || output.length === 0) {
            return details;
        }

        const lines = output.trim().split("\n");

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const parts = line.split(":");
            if (parts.length >= 2) {
                const key = parts[0].trim();
                const value = parts.slice(1).join(":").trim();

                if (key.startsWith("IP4.ADDRESS")) {
                    const ipParts = value.split("/");
                    details.ipAddress = ipParts[0] || "";
                    if (ipParts[1]) {
                        details.subnet = cidrToSubnetMask(ipParts[1]);
                    } else {
                        details.subnet = "";
                    }
                } else if (key === "IP4.GATEWAY") {
                    if (value !== "--") {
                        details.gateway = value;
                    }
                } else if (key.startsWith("IP4.DNS")) {
                    if (value !== "--" && value.length > 0) {
                        details.dns.push(value);
                    }
                } else if (key === "GENERAL.HWADDR") {
                    details.macAddress = value;
                }
            }
        }

        return details;
    }

    function refreshOnConnectionChange(): void {
        if (_refreshInFlight) {
            _refreshQueued = true;
            return;
        }
        _refreshInFlight = true;

        const finishRefresh = () => {
            _refreshInFlight = false;
            if (_refreshQueued) {
                _refreshQueued = false;
                monitorDebounceTimer.start();
            }
        };

        readDevices(() => {
            if (root.serviceRunning && root.wifiEnabled && root.wifiHardwareEnabled) {
                getNetworks(() => finishRefresh());
            } else {
                if (root.networks.length > 0) {
                    for (const ap of root.networks.splice(0))
                        ap.destroy();
                }
                finishRefresh();
            }
        });
    }

    Component.onCompleted: {
        refreshOnConnectionChange();
        loadSavedConnections(() => {});
    }

    Component {
        id: commandProc

        CommandProcess {}
    }

    Component {
        id: apComp

        AccessPoint {}
    }

    Component {
        id: ethComp

        EthernetDevice {}
    }

    Timer {
        id: connectionCheckTimer

        interval: 4000
        onTriggered: {
            if (root.pendingConnection) {
                const connected = root.active && root.active.ssid === root.pendingConnection.ssid;

                if (!connected && root.pendingConnection.callback) {
                    let foundPasswordError = false;
                    for (let i = 0; i < root.activeProcesses.length; i++) {
                        const proc = root.activeProcesses[i];
                        if (proc && proc.stderr && proc.stderr.text) {
                            const error = proc.stderr.text.trim();
                            if (error && error.length > 0) {
                                if (root.isConnectionCommand(proc.cmdArgs)) {
                                    const needsPassword = root.detectPasswordRequired(error);

                                    if (needsPassword && !proc.callbackCalled && root.pendingConnection) {
                                        const pending = root.pendingConnection;
                                        root.pendingConnection = null;
                                        immediateCheckTimer.stop();
                                        immediateCheckTimer.checkCount = 0;
                                        proc.callbackCalled = true;
                                        const result = {
                                            success: false,
                                            output: (proc.stdout && proc.stdout.text) ? proc.stdout.text : "",
                                            error: error,
                                            exitCode: -1,
                                            needsPassword: true
                                        };
                                        if (pending.callback) {
                                            pending.callback(result);
                                        }
                                        if (proc.callback && proc.callback !== pending.callback) {
                                            proc.callback(result);
                                        }
                                        foundPasswordError = true;
                                        break;
                                    }
                                }
                            }
                        }
                    }

                    if (!foundPasswordError) {
                        const pending = root.pendingConnection;
                        const failedSsid = pending.ssid;
                        root.pendingConnection = null;
                        immediateCheckTimer.stop();
                        immediateCheckTimer.checkCount = 0;
                        root.connectionFailed(failedSsid);
                        pending.callback({
                            success: false,
                            output: "",
                            error: "Connection timeout",
                            exitCode: -1,
                            needsPassword: false
                        });
                    }
                } else if (connected) {
                    root.pendingConnection = null;
                    immediateCheckTimer.stop();
                    immediateCheckTimer.checkCount = 0;
                }
            }
        }
    }

    Timer {
        id: immediateCheckTimer

        property int checkCount: 0

        interval: 500
        repeat: true
        triggeredOnStart: false

        onTriggered: {
            if (root.pendingConnection) {
                checkCount++;
                const connected = root.active && root.active.ssid === root.pendingConnection.ssid;

                if (connected) {
                    connectionCheckTimer.stop();
                    immediateCheckTimer.stop();
                    immediateCheckTimer.checkCount = 0;
                    if (root.pendingConnection.callback) {
                        root.pendingConnection.callback({
                            success: true,
                            output: "Connected",
                            error: "",
                            exitCode: 0
                        });
                    }
                    root.pendingConnection = null;
                } else {
                    for (let i = 0; i < root.activeProcesses.length; i++) {
                        const proc = root.activeProcesses[i];
                        if (proc && proc.stderr && proc.stderr.text) {
                            const error = proc.stderr.text.trim();
                            if (error && error.length > 0) {
                                if (root.isConnectionCommand(proc.cmdArgs)) {
                                    const needsPassword = root.detectPasswordRequired(error);

                                    if (needsPassword && !proc.callbackCalled && root.pendingConnection && root.pendingConnection.callback) {
                                        connectionCheckTimer.stop();
                                        immediateCheckTimer.stop();
                                        immediateCheckTimer.checkCount = 0;
                                        const pending = root.pendingConnection;
                                        root.pendingConnection = null;
                                        proc.callbackCalled = true;
                                        const result = {
                                            success: false,
                                            output: (proc.stdout && proc.stdout.text) ? proc.stdout.text : "",
                                            error: error,
                                            exitCode: -1,
                                            needsPassword: true
                                        };
                                        if (pending.callback) {
                                            pending.callback(result);
                                        }
                                        if (proc.callback && proc.callback !== pending.callback) {
                                            proc.callback(result);
                                        }
                                        return;
                                    }
                                }
                            }
                        }
                    }

                    if (checkCount >= 6) {
                        immediateCheckTimer.stop();
                        immediateCheckTimer.checkCount = 0;
                    }
                }
            } else {
                immediateCheckTimer.stop();
                immediateCheckTimer.checkCount = 0;
            }
        }
    }

    Process {
        id: dataUsageProc

        property string iface
        property var cb

        stdout: StdioCollector {
            onStreamFinished: {
                const nums = text.trim().split("\n").map(n => parseInt(n.trim(), 10)).filter(n => !isNaN(n));
                if (nums.length < 2) {
                    if (dataUsageProc.cb)
                        dataUsageProc.cb("");
                    return;
                }
                const human = Units.formatBytes(nums[0] + nums[1]);
                root.ethernetDataUsage = human;
                if (dataUsageProc.cb)
                    dataUsageProc.cb(human);
            }
        }
    }

    Process {
        id: speedProc

        stdout: StdioCollector {
            onStreamFinished: {
                const mbit = parseInt(text.trim(), 10);
                // Disconnected/virtual interfaces report -1 or nothing.
                if (isNaN(mbit) || mbit <= 0) {
                    root.ethernetSpeed = "";
                } else if (mbit >= 1000) {
                    const gbps = mbit / 1000;
                    // TRANSLATORS: %1 = a number
                    root.ethernetSpeed = Tr.tr("%1 Gbps").arg(Number.isInteger(gbps) ? gbps : gbps.toFixed(1));
                } else {
                    // TRANSLATORS: %1 = a number
                    root.ethernetSpeed = Tr.tr("%1 Mbps").arg(mbit);
                }
            }
        }
    }

    Process {
        id: rescanProc

        command: ["nmcli", "dev", root.nmcliCommandWifi, "list", "--rescan", "yes"]
        onExited: root.getNetworks()
    }

    // What `nmcli monitor` would tell
    BusWatch {
        service: "org.freedesktop.NetworkManager"
        matches: ["org.freedesktop.NetworkManager DeviceAdded", "org.freedesktop.NetworkManager DeviceRemoved", "org.freedesktop.NetworkManager.Device StateChanged", "org.freedesktop.NetworkManager.Connection.Active StateChanged", "org.freedesktop.NetworkManager.VPN.Connection VpnStateChanged", "org.freedesktop.NetworkManager.Settings NewConnection", "org.freedesktop.NetworkManager.Settings ConnectionRemoved", "org.freedesktop.NetworkManager.Settings.Connection Updated", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.NetworkManager"]
        onReceived: (member, names) => {
            if (member === "PropertiesChanged" && !names.some(n => ["State", "Connectivity", "PrimaryConnection"].includes(n)))
                return;
            if (["NameOwnerChanged", "NewConnection", "ConnectionRemoved", "Updated"].includes(member) || (root.dialProfiles.length > 0 && member.endsWith("StateChanged")))
                savedDebounceTimer.start();
            monitorDebounceTimer.start();
        }
    }

    Timer {
        id: monitorDebounceTimer

        interval: 250
        onTriggered: root.refreshOnConnectionChange()
    }

    Timer {
        id: savedDebounceTimer

        interval: 300
        onTriggered: root.loadSavedConnections(() => {})
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.nmcli"
        defaultLogLevel: LoggingCategory.Info
    }

    component CommandProcess: Process {
        id: proc

        property var callback: null
        property list<string> cmdArgs: []
        property bool callbackCalled: false
        property int exitCode: 0
        property string secret

        signal processFinished

        onStarted: {
            if (secret.length === 0)
                return;
            write(`${secret}\n`);
            secret = "";
            stdinEnabled = false;
        }

        environment: ({
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8",
                LANGUAGE: "C.UTF-8"
            })

        stdout: StdioCollector {
            id: stdoutCollector
        }

        stderr: StdioCollector {
            id: stderrCollector

            onStreamFinished: {
                const error = text.trim();
                if (error && error.length > 0) {
                    const output = (stdoutCollector && stdoutCollector.text) ? stdoutCollector.text : "";
                    root.handlePasswordRequired(proc, error, output, -1);
                }
            }
        }

        onExited: code => {
            exitCode = code;

            Qt.callLater(() => {
                processFinished();
                proc.destroy();

                if (callbackCalled || !proc.callback)
                    return;

                const output = (stdoutCollector && stdoutCollector.text) ? stdoutCollector.text : "";
                const error = (stderrCollector && stderrCollector.text) ? stderrCollector.text : "";
                const success = exitCode === 0;
                const cmdIsConnection = isConnectionCommand(proc.cmdArgs);

                if (root.handlePasswordRequired(proc, error, output, exitCode))
                    return;

                const needsPassword = cmdIsConnection && root.detectPasswordRequired(error);

                if (!success && cmdIsConnection && root.pendingConnection) {
                    const failedSsid = root.pendingConnection.ssid;
                    root.connectionFailed(failedSsid);
                }

                callbackCalled = true;
                callback({
                    success: success,
                    output: output,
                    error: error,
                    exitCode: proc.exitCode,
                    needsPassword: needsPassword || false
                });
            });
        }
    }

    component AccessPoint: QtObject {
        required property var lastIpcObject
        readonly property string ssid: lastIpcObject.ssid
        readonly property string bssid: lastIpcObject.bssid
        readonly property int strength: lastIpcObject.strength
        readonly property int frequency: lastIpcObject.frequency
        readonly property bool active: lastIpcObject.active
        readonly property string security: lastIpcObject.security
        readonly property bool isSecure: security.length > 0
    }

    component EthernetDevice: QtObject {
        required property var lastIpcObject
        readonly property string iface: lastIpcObject.interface
        readonly property string type: lastIpcObject.type
        readonly property string state: lastIpcObject.state
        readonly property string connection: lastIpcObject.connection
        readonly property bool connected: lastIpcObject.connected
        readonly property bool cable: lastIpcObject.cable ?? true
        readonly property string ipAddress: lastIpcObject.ipAddress ?? ""
        readonly property string gateway: lastIpcObject.gateway ?? ""
        readonly property var dns: lastIpcObject.dns ?? []
        readonly property string subnet: lastIpcObject.subnet ?? ""
        readonly property string macAddress: lastIpcObject.macAddress ?? ""
        readonly property string speed: lastIpcObject.speed ?? ""
    }
}
