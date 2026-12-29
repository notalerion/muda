// SPDX-License-Identifier: GPL-3.0-or-later
// Mobile hotspot: shares this computer's connection over Wi-Fi with a NetworkManager profile of our
// own, which never starts by itself. The password goes to nmcli on its input, never in a command line.
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.services

Scope {
    id: root

    property bool active: false

    readonly property var profile: root.active ? (Nmcli.savedProfiles.find(p => p.name === Nmcli.hotspotName) ?? null) : null
    // The adapter that would send; one that is not in use goes first
    readonly property string card: {
        if (!root.active || !Nmcli.serviceRunning)
            return "";
        const all = Object.keys(Nmcli.deviceInfo).filter(id => Nmcli.deviceInfo[id].type === "wifi" && Nmcli.deviceInfo[id].ap);
        return all.find(id => Nmcli.deviceInfo[id].connection === Nmcli.hotspotName) ?? all.find(id => Nmcli.deviceInfo[id].state !== 100) ?? all[0] ?? "";
    }
    readonly property bool available: root.card !== ""
    readonly property bool on: root.available && Nmcli.deviceInfo[root.card].connection === Nmcli.hotspotName && Nmcli.deviceInfo[root.card].state === 100
    readonly property bool radio: root.active && Nmcli.wifiEnabled && Nmcli.wifiHardwareEnabled
    // The network that turning it on would leave, "" for none
    readonly property string leaves: root.available && !root.on && Nmcli.deviceInfo[root.card].state === 100 ? String(Nmcli.deviceInfo[root.card].connection) : ""
    readonly property string name: root.profile?.ssid || root.computer
    property string computer: "Linux"
    property bool busy: false
    property string error: ""
    // Only between reveal() and hide()
    property string password: ""

    function setOn(on: bool): void {
        if (root.busy || !root.available)
            return;
        root.error = "";
        root.busy = true;
        if (!on) {
            Nmcli.executeCommand(["connection", "down", Nmcli.hotspotName], r => root.done(r), "");
        } else if (root.profile) {
            root.start();
        } else {
            root.random(pw => root.write(root.computer, pw, ok => ok ? root.start() : root.busy = false));
        }
    }

    function start(): void {
        Nmcli.executeCommand(["--wait", "30", "connection", "up", Nmcli.hotspotName, "ifname", root.card], r => root.done(r), "");
    }

    function done(result: var): void {
        root.busy = false;
        if (!result.success)
            root.error = /dnsmasq/i.test(result.error) ? Tr.tr("The program dnsmasq is missing, it gives the other devices their addresses") : Tr.tr("Can't set up mobile hotspot");
        Nmcli.refreshOnConnectionChange();
    }

    // What WPA2 allows, without a space at an end, which nmcli would cut off
    function goodPassword(text: string): bool {
        return /^[!-~][ -~]{6,61}[!-~]$/.test(text);
    }

    function goodName(text: string): bool {
        return text.trim() !== "" && unescape(encodeURIComponent(text.trim())).length <= 32;
    }

    // An empty password keeps the one it has. Running, it starts again with the new ones
    function change(name: string, pw: string): void {
        if (root.busy || !root.goodName(name) || (pw !== "" && !root.goodPassword(pw)))
            return;
        root.error = "";
        root.busy = true;
        root.password = "";
        const wasOn = root.on;
        const go = secret => root.write(name.trim(), secret, ok => ok && wasOn ? root.start() : root.busy = false);
        if (pw === "" && !root.profile)
            root.random(go);
        else
            go(pw);
    }

    function write(name: string, pw: string, next: var): void {
        const settings = ["802-11-wireless.mode", "ap", "802-11-wireless-security.key-mgmt", "wpa-psk", "802-11-wireless-security.proto", "rsn", "802-11-wireless-security.pairwise", "ccmp", "802-11-wireless-security.group", "ccmp", "ipv4.method", "shared", "ipv6.method", "disabled"];
        const command = root.profile ? ["connection", "modify", root.profile.uuid, "802-11-wireless.ssid", name] : ["connection", "add", "type", "wifi", "ifname", "*", "con-name", Nmcli.hotspotName, "autoconnect", "no", "ssid", name, ...settings];
        const finish = result => {
            if (!result.success)
                root.error = Tr.tr("Can't save the hotspot");
            Nmcli.loadSavedConnections(() => next(result.success));
        };
        Nmcli.executeCommand(command, made => {
            if (!made.success || pw === "")
                finish(made);
            else
                Nmcli.executeCommand(["connection", "edit", Nmcli.hotspotName], finish, `set 802-11-wireless-security.psk ${pw}\nsave\nquit`);
        }, "");
    }

    function reveal(): void {
        if (root.profile)
            Nmcli.executeCommand(["-s", "-g", "802-11-wireless-security.psk", "connection", "show", root.profile.uuid], r => {
                // It comes with \ before : and \
                root.password = r.success ? r.output.replace(/\n$/, "").replace(/\\([:\\])/g, "$1") : "";
            }, "");
    }

    function hide(): void {
        root.password = "";
    }

    function random(next: var): void {
        maker.next = next;
        maker.running = true;
    }

    Process {
        id: maker

        property var next: null

        // Without the letters and digits that look alike
        command: ["python3", "-Ic", "import secrets; print(''.join(secrets.choice('abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789') for _ in range(10)), end='')"]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = maker.next;
                maker.next = null;
                if (text !== "")
                    next?.(text);
                else
                    root.busy = false;
            }
        }
    }

    FileView {
        path: root.active ? "/etc/hostname" : ""
        printErrors: false
        onLoaded: root.computer = text().trim().slice(0, 32) || "Linux"
    }
}
