// SPDX-License-Identifier: GPL-3.0-or-later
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
    readonly property var cables: (root.net?.cards ?? []).filter(c => c.kind === "ethernet")
    readonly property int limit: GlobalConfig.nexus.maxNetworksShown
    readonly property int amount: root.net?.networks.length ?? 0
    property string importAnswer: ""
    property string asked: ""

    function removal(key: string, off: bool, run: var): var {
        const sure = root.asked === key;
        return {
            text: sure ? Tr.tr("Press again") : Tr.tr("Remove"),
            bad: sure,
            off,
            run: () => {
                root.asked = sure ? "" : key;
                if (sure)
                    run();
            }
        };
    }

    function cardText(c: var): string {
        return c.connected ? [Tr.trCtx("Connected", "ethernet link state"), c.speed > 0 ? `${c.speed} Mbit/s` : "", c.ip].filter(Boolean).join("  ·  ") : c.connecting ? Tr.tr("Connecting...") : c.cable ? Tr.trCtx("Not connected", "ethernet link state") : Tr.tr("The cable is not plugged in");
    }

    function vpnText(v: var): string {
        if (v.error)
            return v.error;
        if (!v.selected)
            return Tr.tr("Not connected");
        return [v.busy ? Tr.tr("One moment...") : v.connected ? Tr.trCtx("Connected", "vpn state") : Tr.tr("Not connected"), v.connected ? v.own?.interface ?? "" : "", v.ping >= 0 ? Tr.tr("%1 ms").arg(v.ping) : ""].filter(Boolean).join("  ·  ");
    }

    title: Tr.tr("Network")
    Component.onCompleted: {
        root.net?.clearError();
        root.net?.watch(true);
    }
    Component.onDestruction: root.net?.watch(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Timer {
            running: root.asked !== ""
            interval: 6000
            onTriggered: root.asked = ""
        }

        Timer {
            running: root.visible && Boolean(root.net?.wifiEnabled)
            repeat: true
            interval: GlobalConfig.nexus.networkRescanInterval
            onTriggered: root.net.rescan()
        }

        Timer {
            running: root.visible
            repeat: true
            triggeredOnStart: true
            interval: 5000
            onTriggered: root.net?.refreshVpn()
        }

        Group {
            first: true

            InfoRow {
                icon: !root.net?.connected ? "signal_wifi_off" : root.net.type === "ethernet" ? "lan" : "signal_wifi_4_bar"
                label: !root.net?.connected ? Tr.tr("Not connected") : root.net.type === "ethernet" ? Tr.tr("Cable") : root.net.ssid
                subtext: root.net?.connected ? root.net.internetText : root.net?.wifiProblemText ?? ""
                actions: root.net?.portal ? [{ text: Tr.tr("Open sign-in page"), off: root.net.portalOpen, run: () => root.net.openPortal() }] : []
            }

            ToggleRow {
                text: Tr.tr("Airplane mode")
                subtext: Tr.tr("Turns Wi-Fi and Bluetooth off")
                checked: Boolean(root.net?.airplane)
                onToggled: root.net.setAirplane(checked)
            }
        }

        Group {
            visible: root.cables.length > 0
            title: Tr.tr("Ethernet")

            Repeater {
                model: root.cables.length

                InfoRow {
                    id: cable

                    required property int index
                    readonly property var c: root.cables[cable.index] ?? ({})
                    readonly property bool failed: root.net?.connectErrorSsid === cable.c.id

                    icon: cable.c.connected ? "lan" : "settings_ethernet"
                    label: cable.c.profile || Tr.tr("Wired connection")
                    subtext: cable.failed ? root.net.connectError : root.net?.repairOf(cable.c.id ?? "", Boolean(cable.c.connected)) || root.cardText(cable.c)
                    value: cable.c.id ?? ""
                    actions: [
                        ...(cable.failed && root.net.connectFix !== "" ? [{ text: root.net.connectFix, run: () => root.net.fixConnect() }] : cable.c.connected || cable.c.cable ? [{ text: cable.c.connected ? Tr.tr("Disconnect") : Tr.tr("Connect"), off: Boolean(cable.c.connecting), run: () => root.net.setCard(cable.c.id, !cable.c.connected) }] : []),
                        { text: Tr.tr("Details"), run: () => root.nState.openNetwork("", cable.c.id) }
                    ]
                }
            }
        }

        Group {
            title: Tr.tr("Wi-Fi")

            ToggleRow {
                enabled: !["service", "adapter", "switch"].includes(root.net?.wifiProblem ?? "")
                text: Tr.tr("Wi-Fi")
                subtext: root.net?.wifiProblemText || (root.net?.scanning ? Tr.tr("Looking for networks...") : root.amount === 0 ? Tr.tr("No networks found") : "")
                checked: Boolean(root.net?.wifiEnabled)
                onToggled: root.net.setWifi(checked)
            }

            NetworkList {
                nState: root.nState
                net: root.net
                shown: root.net?.wifiEnabled ? root.net.networks.slice(0, root.limit) : []
            }

            NavRow {
                visible: Boolean(root.net?.wifiEnabled) && root.amount > root.limit
                icon: "expand_content"
                text: Tr.tr("Show all networks (%1)").arg(root.amount)
                onClicked: root.nState.openSubPage("network/AllNetworksPage.qml")
            }

            NavRow {
                icon: "bookmark"
                text: Tr.tr("Saved networks")
                onClicked: root.nState.openSubPage("network/SavedNetworksPage.qml")
            }

            NavRow {
                icon: "add"
                text: Tr.tr("Add network")
                disabled: !root.net?.wifiEnabled
                onClicked: root.nState.openSubPage("network/AddNetworkPage.qml")
            }
        }

        Group {
            title: Tr.tr("VPN")

            Repeater {
                model: root.net?.vpns.length ?? 0

                InfoRow {
                    id: vpn

                    required property int index
                    readonly property var v: root.net?.vpns[vpn.index] ?? ({})

                    icon: vpn.v.connected ? "vpn_key" : "vpn_key_off"
                    label: vpn.v.name ?? ""
                    subtext: root.vpnText(vpn.v)
                    value: ""
                    actions: [
                        vpn.v.own ? {
                            text: Tr.tr("Edit"),
                            off: vpn.v.busy,
                            run: () => {
                                root.nState.editingVpnIndex = vpn.v.index;
                                root.nState.openSubPage("network/AddVpnPage.qml");
                            }
                        } : root.removal(`vpn ${vpn.v.name}`, Boolean(vpn.v.busy), () => root.net.removeVpn(vpn.v.index)),
                        { text: !vpn.v.selected ? Tr.tr("Use this one") : vpn.v.connected ? Tr.tr("Disconnect") : Tr.tr("Connect"), off: vpn.v.busy, run: () => root.net.toggleVpn(vpn.v.index) }
                    ]
                }
            }

            RowButton {
                icon: "upload_file"
                text: Tr.tr("Import a file")
                subtext: root.importAnswer || "WireGuard .conf, OpenVPN .ovpn"
                onClicked: root.net.pickFile("vpn", path => root.net.importVpn(path, r => root.importAnswer = r.success ? r.name : r.error))
            }

            NavRow {
                icon: "add"
                text: Tr.tr("Add provider")
                onClicked: {
                    root.nState.editingVpnIndex = -1;
                    root.nState.openSubPage("network/AddVpnPage.qml");
                }
            }
        }

        Group {
            visible: Boolean(root.net?.hasModem) || (root.net?.dialUps.length ?? 0) > 0 || root.cables.length > 0
            title: Tr.tr("Mobile and PPPoE")

            Repeater {
                model: root.net?.dialUps ?? []

                InfoRow {
                    id: dialUp

                    required property var modelData

                    icon: "signal_cellular_alt"
                    label: dialUp.modelData.name
                    subtext: dialUp.modelData.active ? Tr.tr("Connected") : Tr.tr("Not connected")
                    actions: [
                        root.removal(dialUp.modelData.uuid, false, () => root.net.removeDialUp(dialUp.modelData.uuid)),
                        { text: dialUp.modelData.active ? Tr.tr("Disconnect") : Tr.tr("Connect"), run: () => root.net.setDialUp(dialUp.modelData.uuid, !dialUp.modelData.active) }
                    ]
                }
            }

            NavRow {
                icon: "add"
                text: Tr.tr("Add a connection")
                onClicked: root.nState.openSubPage("network/DialUpPage.qml")
            }
        }
    }
}
