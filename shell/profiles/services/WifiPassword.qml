// SPDX-License-Identifier: GPL-3.0-or-later
// Saved Wi-Fi that refuses its saved password: said once by a notice, and by its row until it works again.
// New: looked at nm-applet, which is asked by NetworkManager as its secret agent and opens a window by itself
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    readonly property var refused: Nmcli.savedWifi.filter(p => kept.values.refused.includes(p.uuid)).map(p => p.ssid)

    readonly property var untrusted: Nmcli.savedWifi.filter(p => kept.values.refused.includes(p.uuid) && kept.values.untrusted.includes(p.uuid)).map(p => p.ssid)

    signal pressed(ssid: string)

    function textOf(ssid: string): string {
        if (root.untrusted.includes(ssid))
            return NetworkSignIn.describe("certificate");
        return root.refused.includes(ssid) ? Tr.tr("The saved password is no longer right") : "";
    }

    // https://networkmanager.dev/docs/api/latest/nm-dbus-types.html#NMDeviceState and #NMDeviceStateReason
    readonly property int needsAuth: 60
    readonly property int preparing: 40
    readonly property int configuring: 50
    readonly property int failed: 120
    readonly property int brokenOff: 8
    readonly property int noSecrets: 7
    readonly property int closeEnough: 50
    // By path of the card: how often the network broke off while the password was compared
    property var refusals: ({})
    // By path of the card: when its try began, in seconds
    property var begun: ({})

    // A signal that is too weak ends as "no secrets" too, but asks again without "broken off":
    // https://github.com/NetworkManager/NetworkManager/blob/1.58.1/src/core/devices/wifi/nm-device-wifi.c, supplicant_connection_timeout_cb
    function moved(card: string, now: int, reason: int): void {
        if (now === root.preparing)
            root.begun[card] = Date.now() / 1000;
        if (now === root.preparing || now === root.configuring)
            return;
        const before = root.refusals[card] ?? 0;
        root.refusals[card] = now === root.needsAuth && reason === root.brokenOff ? before + 1 : 0;
        if (now === root.failed && reason === root.noSecrets && before > 0)
            root.judge(card, before);
    }

    function judge(card: string, times: int): void {
        const uuid = Object.values(Nmcli.deviceInfo).find(d => d.path === card)?.uuid ?? "";
        const profile = Nmcli.savedWifi.find(p => p.uuid === uuid);
        const near = Nmcli.networks.find(n => n.ssid === profile?.ssid);
        if (!near || kept.values.refused.includes(uuid))
            return;
        if (profile.security.startsWith("wpa-eap")) {
            root.askJournal(card, profile);
            return;
        }
        if (!["wpa-psk", "sae"].includes(profile.security))
            return;
        if (times < 2 && profile.security !== "sae" && near.strength < root.closeEnough)
            return;
        kept.change({ refused: [...kept.values.refused, uuid] });
        if (Nmcli.joiningSsid !== profile.ssid)
            root.tell(uuid, profile.ssid);
    }

    // A school or company: the same signal for a wrong password and a certificate that is not trusted, only the journal knows which
    function askJournal(card: string, profile: var): void {
        const since = root.begun[card];
        if (!since || NetworkSignIn.open || NetworkSignIn.repairing)
            return;
        const byHand = Nmcli.joiningSsid === profile.ssid;
        NetworkSignIn.ask({
            do: "explain",
            since: since,
            reason: 0,
            enterprise: true
        }, r => {
            if (!["user", "certificate"].includes(r.kind) || kept.values.refused.includes(profile.uuid))
                return;
            const others = kept.values.untrusted.filter(uuid => uuid !== profile.uuid);
            kept.change({
                refused: [...kept.values.refused, profile.uuid],
                untrusted: r.kind === "certificate" ? [...others, profile.uuid] : others
            });
            if (!byHand)
                root.tellSignIn(profile, r.kind);
        });
    }

    function tellSignIn(profile: var, kind: string): void {
        notices.tell(Tr.tr("%1 does not let this computer in").arg(profile.ssid), NetworkSignIn.describe(kind), "network-wireless", {
            about: profile.uuid,
            buttons: [["signin", Tr.tr("Sign in")]],
            pressed: key => {
                if (key === "signin")
                    NetworkSignIn.show(profile.ssid, "", false);
            }
        });
    }

    function tell(uuid: string, ssid: string): void {
        notices.tell(Tr.tr("The password of %1 is no longer right").arg(ssid), Tr.tr("It was changed, or another router has the same name. Until then this computer does not connect to it."), "network-wireless", {
            about: uuid,
            buttons: [["new", Tr.tr("Enter the new one")]],
            pressed: key => {
                if (key === "new")
                    root.pressed(ssid);
            }
        });
    }

    function forgetWhatWorks(): void {
        const works = Object.values(Nmcli.deviceInfo).filter(d => d.state === 100).map(d => d.uuid);
        const left = kept.values.refused.filter(uuid => !works.includes(uuid) && (Nmcli.savedWifi.length === 0 || Nmcli.savedWifi.some(p => p.uuid === uuid)));
        if (left.length === kept.values.refused.length)
            return;
        kept.values.refused.filter(uuid => !left.includes(uuid)).forEach(notices.takeBack);
        kept.change({ refused: left, untrusted: kept.values.untrusted.filter(uuid => left.includes(uuid)) });
    }

    Connections {
        target: Nmcli

        function onDeviceInfoChanged(): void {
            root.forgetWhatWorks();
        }

        function onSavedProfilesChanged(): void {
            root.forgetWhatWorks();
        }

        function onMoved(what: list<string>): void {
            if (what.length === 4)
                root.moved(what[0], Number(what[1]), Number(what[3]));
        }
    }

    Kept {
        id: kept

        name: "wifi-passwords"
        standards: ({ refused: [], untrusted: [] })
        onSettledChanged: root.forgetWhatWorks()
    }

    Notices {
        id: notices

        app: Tr.tr("Network")
    }
}
