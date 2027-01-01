// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/NetworkPage.qml and NetworkExtras.qml of the style nothing, NetworkDetailPage.qml and EthernetDetailPage.qml beside it: one page of the four
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    readonly property string ssid: nState.selectedNetworkSsid
    readonly property string cardId: nState.selectedEthernetInterface
    readonly property bool cable: root.cardId !== ""
    readonly property var near: root.cable ? null : root.net?.networks.find(n => n.ssid === root.ssid) ?? null
    readonly property var card: root.net?.cards.find(c => root.cable ? c.id === root.cardId : c.kind === "wifi" && c.connected && root.near?.active) ?? null
    readonly property var saved: root.cable ? null : root.net?.known.find(k => k.ssid === root.ssid) ?? null
    readonly property string uuid: (root.cable ? root.card?.uuid : root.saved?.uuid) ?? ""
    readonly property bool connected: Boolean(root.card?.connected)
    readonly property bool failed: root.net?.connectErrorSsid === (root.cable ? root.cardId : root.ssid)

    property var profile: null
    property bool custom: false
    property var code: []
    property string codeError: ""

    readonly property var facts: Object.assign({}, root.card, {
        dns: (root.card?.dns ?? []).join(", "),
        speed: root.card?.speed > 0 ? `${root.card.speed} Mbit/s` : "",
        usage: root.cable ? root.net?.usage : ""
    }, root.near ? {
        signal: `${root.near.strength} %`,
        security: root.near.security || Tr.trCtx("Open", "wifi security type"),
        frequency: root.near.frequency > 0 ? Tr.tr("%1 MHz").arg(root.near.frequency) : ""
    } : {})

    property var address: null
    property string method: "auto"
    property bool saving: false
    property string addressError: ""
    readonly property bool manual: root.method === "manual"
    readonly property bool ownDns: root.method !== "auto"
    readonly property var typed: ({
            method: root.method,
            address: root.manual ? ip.text.trim() : "",
            gateway: root.manual ? gateway.text.trim() : "",
            dns: root.ownDns ? root.servers(dns.text).join(", ") : ""
        })
    readonly property bool changed: root.address !== null && ["method", "address", "gateway", "dns"].some(k => root.typed[k] !== root.address[k])
    readonly property bool good: (!root.manual || ip.text.trim() !== "" && root.isPlace(ip.text) && root.isOne(gateway.text)) && (!root.ownDns || root.areAll(dns.text))

    function isOne(text: string): bool {
        return text.trim() === "" || root.net.isAddress(text.trim());
    }

    function isPlace(text: string): bool {
        return text.trim() === "" || root.net.isPlace(text.trim());
    }

    function servers(text: string): var {
        return text.split(/[,; ]+/).filter(d => d !== "");
    }

    function areAll(text: string): bool {
        return root.servers(text).every(root.net.isAddress);
    }

    function load(): void {
        root.profile = null;
        root.address = null;
        root.custom = false;
        root.code = [];
        root.codeError = "";
        const asked = root.uuid;
        if (asked === "")
            return;
        root.net.readProfile(asked, p => {
            if (asked === root.uuid)
                root.profile = p;
        });
        root.readAddress();
    }

    function readAddress(): void {
        const asked = root.uuid;
        root.net.readAddress(asked, a => {
            if (!a || asked !== root.uuid)
                return;
            ip.write(a.address);
            gateway.write(a.gateway);
            dns.write(a.dns);
            root.method = a.method;
            root.address = {
                method: a.method,
                address: a.method === "manual" ? a.address : "",
                gateway: a.method === "manual" ? a.gateway : "",
                dns: a.method === "auto" ? "" : a.dns
            };
        });
    }

    function choose(method: string): void {
        root.method = method;
        if (method === "manual" && ip.text === "" && root.card?.ip) {
            ip.write(`${root.card.ip}/${root.card.prefix}`);
            gateway.write(root.card.gateway);
        }
        if (method !== "auto" && dns.text === "" && root.card)
            dns.write(root.card.dns.filter(root.net.isAddress).join(", "));
    }

    function save(): void {
        if (!root.good || !root.changed || root.saving)
            return;
        root.saving = true;
        root.addressError = "";
        root.net.writeAddress(root.uuid, root.typed, said => {
            root.saving = false;
            root.addressError = said.success ? "" : Tr.tr("Not saved. Check the values.");
            if (said.success)
                root.readAddress();
        });
    }

    function set(changes: var): void {
        root.net.changeProfile(root.uuid, changes, p => {
            if (p)
                root.profile = p;
        });
    }

    function share(): void {
        root.codeError = "";
        if (root.code.length > 0) {
            root.code = [];
            return;
        }
        root.net.shareProfile(root.uuid, said => {
            root.code = said.rows;
            root.codeError = said.error;
        });
    }

    title: root.cable ? root.card?.profile || root.cardId : root.ssid || Tr.tr("Network")
    isSubPage: true
    onUuidChanged: root.load()
    Component.onCompleted: root.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Timer {
            running: root.visible && root.cable && root.connected
            repeat: true
            triggeredOnStart: true
            interval: 5000
            onTriggered: root.net.readUsage(root.cardId)
        }

        Group {
            first: true

            InfoRow {
                icon: root.connected ? "link" : "link_off"
                label: root.connected ? Tr.tr("Connected") : root.card?.connecting || root.near?.connecting ? Tr.tr("Connecting...") : root.cable && !root.card?.cable ? Tr.tr("The cable is not plugged in") : Tr.tr("Not connected")
                subtext: root.failed ? root.net.connectError : root.net?.repairOf(root.cable ? root.cardId : root.ssid, root.connected) ?? ""
                actions: [
                    ...(root.failed && root.net.connectFix !== "" ? [{ text: root.net.connectFix, run: () => root.net.fixConnect() }] : []),
                    ...(root.connected ? [{ text: Tr.tr("Disconnect"), run: () => root.cable ? root.net.setCard(root.cardId, false) : root.net.disconnect() }] : root.cable ? (root.card?.cable ? [{ text: Tr.tr("Connect"), run: () => root.net.setCard(root.cardId, true) }] : []) : root.near ? [{ text: Tr.tr("Connect"), run: () => root.net.connect(root.ssid, "") }] : [])
                ]
            }

            ConfirmRow {
                visible: root.saved !== null
                action: Tr.tr("Forget")
                question: Tr.tr("Press again")
                onConfirmed: {
                    root.net.forget(root.ssid);
                    root.nState.closeSubPage();
                }
            }
        }

        Group {
            visible: root.connected
            title: Tr.tr("Connection")

            Repeater {
                model: [
                    { key: "signal", icon: "signal_wifi_4_bar", label: Tr.tr("Signal") },
                    { key: "security", icon: "lock", label: Tr.tr("Security") },
                    { key: "frequency", icon: "graphic_eq", label: Tr.tr("Frequency") },
                    { key: "id", icon: "settings_ethernet", label: Tr.trCtx("Interface", "network interface") },
                    { key: "speed", icon: "speed", label: Tr.tr("Speed") },
                    { key: "usage", icon: "swap_vert", label: Tr.tr("Data") },
                    { key: "ip", icon: "lan", label: Tr.tr("IP address") },
                    { key: "gateway", icon: "router", label: Tr.tr("Gateway") },
                    { key: "dns", icon: "dns", label: "DNS" },
                    { key: "ipv6", icon: "lan", label: "IPv6" },
                    { key: "mac", icon: "memory", label: Tr.tr("MAC address") }
                ]

                InfoRow {
                    required property var modelData

                    visible: value !== ""
                    icon: modelData.icon
                    label: modelData.label
                    value: String(root.facts[modelData.key] ?? "")
                }
            }

            RowButton {
                icon: "content_copy"
                text: Tr.tr("Copy")
                onClicked: SettingsData.copy([["IP", root.facts.ip], [Tr.tr("Gateway"), root.facts.gateway], ["DNS", root.facts.dns], ["IPv6", root.facts.ipv6], [Tr.tr("MAC address"), root.facts.mac]].filter(f => f[1]).map(f => f.join("\t")).join("\n"))
            }
        }

        Group {
            visible: root.uuid !== ""
            title: Tr.tr("Behaviour")

            ToggleRow {
                icon.name: "wifi"
                text: Tr.tr("Connect automatically")
                checked: Boolean(root.cable ? root.card?.autoconnect : root.saved?.autoconnect)
                onToggled: root.net.setProfileAutoconnect(root.uuid, checked)
            }

            ToggleRow {
                readonly property string choice: String((root.cable ? root.card?.meteredChoice : root.saved?.metered) ?? "unknown")

                icon.name: "speed"
                text: Tr.tr("Metered")
                subtext: Tr.tr("Apps use less data")
                checked: choice === "yes" || choice === "unknown" && Boolean(root.card?.metered)
                onToggled: root.net.setMetered(root.uuid, checked ? "yes" : "no")
            }

            ToggleRow {
                visible: root.profile !== null
                icon.name: "bookmark"
                text: Tr.tr("Use this network first")
                subtext: Tr.tr("When there are two at once")
                checked: Boolean(root.profile?.first)
                onToggled: root.set({ first: checked })
            }

            ToggleRow {
                visible: Boolean(root.profile?.wifi)
                icon.name: "eye"
                text: Tr.tr("Hidden network")
                subtext: Tr.tr("It does not show its name")
                checked: Boolean(root.profile?.hidden)
                onToggled: root.set({ hidden: checked })
            }

            RowButton {
                visible: Boolean(root.profile?.shares)
                icon: "qr_code"
                text: root.code.length > 0 ? Tr.tr("Hide") : Tr.tr("Share")
                subtext: root.codeError || Tr.tr("A code for the phone; the password is in it")
                onClicked: root.share()
            }
        }

        QrPicture {
            Layout.topMargin: Tokens.spacing.medium
            visible: root.code.length > 0
            rows: root.code
        }

        Group {
            visible: Boolean(root.profile?.signIn) || root.cable && Boolean(root.card?.cable)
            title: Tr.tr("Sign-in")

            RowButton {
                icon: "person"
                text: root.profile?.signIn ? Tr.tr("Change") : Tr.tr("Sign in")
                subtext: root.profile?.signIn ? root.profile.user : Tr.tr("If the cable wants a user name")
                onClicked: root.cable ? root.net.signInCable(root.cardId) : root.net.signIn(root.ssid)
            }

            NoteText {
                bad: true
                text: root.profile?.unchecked ? Tr.tr("The certificate of this network is not checked: somebody else could pretend to be it.") : ""
            }
        }

        Group {
            visible: root.profile !== null
            title: Tr.tr("Compatibility")

            ChoiceRow {
                icon: "wifi"
                label: Tr.tr("Compatibility")
                subtext: Tr.tr("For this network only")
                choices: [["automatic", Tr.tr("Automatic")], ["old", Tr.tr("Old equipment")], ["custom", Tr.tr("Custom")]].map(c => ({ text: c[1], value: c[0] }))
                value: root.custom ? "custom" : root.profile?.compatibility ?? "automatic"
                onPicked: value => {
                    root.custom = value === "custom";
                    if (!root.custom)
                        root.set({ compatibility: value });
                }
            }

            Repeater {
                model: [
                    { key: "tls", needs: "signIn", text: Tr.tr("Older encryption for the sign-in"), sub: "TLS 1.0, TLS 1.1" },
                    { key: "frames", needs: "wifi", text: Tr.tr("Protected management frames optional"), sub: "" },
                    { key: "wpa2", needs: "personal", text: Tr.tr("WPA2 only"), sub: "" },
                    { key: "dhcp", needs: "", text: Tr.tr("Patient with the address"), sub: Tr.tr("Slow or strict router, cable without one") },
                    { key: "power", needs: "wifi", text: Tr.tr("Keep the card awake"), sub: Tr.tr("Weak signal; uses more battery") },
                    { key: "ipv6", needs: "", text: Tr.tr("IPv6"), sub: Tr.tr("Off where it is broken") }
                ]

                ToggleRow {
                    required property var modelData

                    visible: (root.custom || root.profile?.compatibility === "custom") && (modelData.needs === "" || Boolean(root.profile?.[modelData.needs]))
                    text: modelData.text
                    subtext: modelData.sub
                    checked: Boolean(root.profile?.[modelData.key])
                    onToggled: root.set({ [modelData.key]: checked })
                }
            }

            ChoiceRow {
                visible: Boolean(root.profile?.wifi) && (root.custom || root.profile.compatibility === "custom")
                icon: "signal"
                label: Tr.tr("Band")
                choices: [["", Tr.tr("Automatic")], ["2.4", "2.4 GHz"], ["5", "5 GHz"], ["6", "6 GHz"]].map(c => ({ text: c[1], value: c[0] }))
                value: root.profile?.band ?? ""
                onPicked: value => root.set({ band: value })
            }

            ChoiceRow {
                icon: "shield"
                label: Tr.tr("Address of the card")
                subtext: Tr.tr("Some networks refuse a random one")
                fallbackText: Tr.tr("Custom")
                choices: [["", Tr.tr("Default")], ["fixed", Tr.tr("The real one")], ["stable", Tr.tr("Random, same here")], ["random", Tr.tr("Random each time")]].map(c => ({ text: c[1], value: c[0] }))
                value: root.profile?.mac ?? ""
                onPicked: value => root.set({ mac: value })
            }

            ToggleRow {
                icon.name: "globe"
                text: Tr.tr("Automatic proxy")
                checked: root.profile?.proxy === "auto"
                onToggled: root.set({ proxy: checked ? "auto" : "none", proxyUrl: script.text.trim() })
            }

            TextFieldRow {
                id: script

                visible: root.profile?.proxy === "auto"
                label: Tr.tr("Its script, then Enter")
                placeholderText: "http://proxy/proxy.pac"
                value: root.profile?.proxyUrl ?? ""
                onAccepted: value => root.set({ proxy: "auto", proxyUrl: value.trim() })
            }
        }

        Group {
            visible: root.address !== null
            title: Tr.tr("IPv4")

            ChoiceRow {
                icon: "globe"
                label: Tr.tr("IP assignment")
                choices: [{ text: Tr.tr("Automatic (DHCP)"), value: "auto" }, { text: Tr.tr("Automatic, DNS only"), value: "auto-dns" }, { text: Tr.trCtx("Manual", "ip configuration method"), value: "manual" }]
                value: root.method
                onPicked: value => root.choose(value)
            }

            TextFieldRow {
                id: ip

                visible: root.manual
                label: Tr.tr("Address / prefix length")
                subtext: Tr.tr("IP and prefix, e.g. 192.168.1.50/24")
                errorText: Tr.tr("Enter a valid address in CIDR notation")
                validate: root.isPlace
                onAccepted: gateway.takeKeys()
            }

            TextFieldRow {
                id: gateway

                visible: root.manual
                label: Tr.tr("Gateway")
                subtext: "192.168.1.1"
                errorText: Tr.tr("Enter a valid gateway address")
                validate: root.isOne
                onAccepted: dns.takeKeys()
            }

            TextFieldRow {
                id: dns

                visible: root.ownDns
                label: Tr.tr("DNS servers")
                subtext: Tr.tr("Comma-separated")
                errorText: Tr.tr("Enter valid DNS server addresses")
                validate: root.areAll
                onAccepted: root.save()
            }

            RowButton {
                visible: root.changed || root.saving
                icon: "check"
                text: root.saving ? Tr.tr("One moment...") : Tr.tr("Apply")
                disabled: root.saving || !root.good
                onClicked: root.save()
            }

            NoteText {
                bad: true
                text: root.addressError
            }
        }
    }
}
