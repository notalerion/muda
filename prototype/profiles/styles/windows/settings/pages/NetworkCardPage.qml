// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Everything of one cable card; NetworkWifiCardPage shows the same for Wi-Fi
Page {
    id: root

    property string kind: "ethernet"
    readonly property var net: root.services?.network ?? null
    readonly property var cards: (root.net?.cards ?? []).filter(c => c.kind === root.kind)
    readonly property var card: root.cards.find(c => c.connected) ?? root.cards[0] ?? null
    readonly property string uuid: String(root.card?.uuid ?? "")
    readonly property var ap: root.kind === "wifi" ? ((root.net?.networks ?? []).find(n => n.active) ?? null) : null
    property var address: null
    property bool editing: false
    property string saveError: ""

    function readAddress(): void {
        root.editing = false;
        root.address = null;
        if (root.uuid !== "")
            root.net.readAddress(root.uuid, cfg => root.address = cfg);
    }

    function speedText(mbit: int): string {
        return mbit <= 0 ? "" : mbit >= 1000 ? `${mbit / 1000} Gbps` : `${mbit} Mbps`;
    }

    onUuidChanged: root.readAddress()
    Component.onCompleted: root.readAddress()

    LinkRow {
        page: root
        icon: root.kind === "wifi" ? "wifi" : "ethernet"
        title: root.kind === "wifi" ? (root.net?.ssid || root.tr("Wi-Fi")) : (root.card?.profile || root.tr("Ethernet"))
        sub: !root.card ? root.tr("No network adapter found") : root.card.connected ? root.net.internetText : root.card.connecting ? root.tr("Connecting...") : root.kind === "ethernet" && !root.card.cable ? root.tr("The network cable is unplugged") : root.tr("Not connected")
        arrow: false

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            visible: root.card !== null && (root.kind === "wifi" ? root.card.connected : root.card.cable)
            text: root.card?.connected ? root.tr("Disconnect") : root.tr("Connect")
            onClicked: root.net.setCard(root.card.id, !root.card.connected)
        }
    }
    Card {
        page: root
        visible: root.card !== null && root.net.connectErrorSsid === root.card.id || Boolean(root.net?.repairing)

        Column {
            width: parent.width
            spacing: 10

            ErrorLabel {
                page: root
                width: parent.width
                text: root.net?.connectError ?? ""
            }
            Label {
                page: root
                visible: text !== ""
                text: root.net?.repairText ?? ""
            }
            PushButton {
                page: root
                visible: Boolean(root.net?.connectFix)
                text: root.net?.connectFix ?? ""
                onClicked: root.net.fixConnect()
            }
        }
    }
    SwitchRow {
        page: root
        visible: root.uuid !== ""
        title: root.kind === "wifi" ? root.tr("Connect automatically when in range") : root.tr("Connect automatically")
        on: Boolean(root.card?.autoconnect)
        onMoved: v => root.net.setProfileAutoconnect(root.uuid, v)
    }
    SwitchRow {
        page: root
        visible: root.uuid !== ""
        title: root.tr("Metered connection")
        sub: root.tr("Some apps might work differently to reduce data usage when you're connected to this network")
        on: Boolean(root.card) && (root.card.meteredChoice === "yes" || root.card.meteredChoice === "unknown" && root.card.metered)
        onMoved: v => root.net.setMetered(root.uuid, v ? "yes" : "no")
    }

    LinkRow {
        page: root
        visible: root.kind === "ethernet" && root.uuid === "" && Boolean(root.card?.cable)
        icon: "person"
        title: root.tr("Sign-in")
        sub: root.tr("For networks that want a user name on the cable too")
        arrow: false

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            text: root.tr("Sign in")
            onClicked: root.net.signInCable(root.card.id)
        }
    }

    Card {
        page: root
        visible: root.uuid !== ""
        z: 2

        Column {
            width: parent.width
            spacing: 14

            Item {
                width: parent.width
                height: 32

                Label {
                    page: root
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("IP assignment:")
                }
                Label {
                    page: root
                    x: 220
                    anchors.verticalCenter: parent.verticalCenter
                    text: !root.address ? "" : root.address.method === "manual" ? root.tr("Manual") : root.tr("Automatic (DHCP)")
                }
                PushButton {
                    anchors.right: parent.right
                    page: root
                    visible: !root.editing
                    enabled: root.address !== null
                    text: root.tr("Edit")
                    onClicked: {
                        ip.text = root.address.address || (root.card.ip ? `${root.card.ip}/${root.card.prefix}` : "");
                        gateway.text = root.address.gateway || root.card.gateway;
                        dns.text = root.address.dns || root.card.dns.join(", ");
                        manual.on = root.address.method === "manual";
                        root.saveError = "";
                        root.editing = true;
                    }
                }
            }
            Item {
                width: parent.width
                height: 20
                visible: !root.editing

                Label {
                    page: root
                    text: root.tr("DNS server assignment:")
                }
                Label {
                    page: root
                    x: 220
                    text: !root.address ? "" : root.address.method === "auto" ? root.tr("Automatic (DHCP)") : root.tr("Manual")
                }
            }

            Column {
                width: parent.width
                visible: root.editing
                spacing: 12

                Item {
                    id: manual

                    property bool on: false

                    width: 280
                    height: 32

                    Label {
                        page: root
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.tr("Manual")
                    }
                    RowSwitch {
                        anchors.rightMargin: 0
                        page: root
                        on: manual.on
                        onMoved: v => manual.on = v
                    }
                }
                Field {
                    id: ip

                    readonly property bool good: {
                        const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\/(\d{1,2})$/.exec(text.trim());
                        return m !== null && m.slice(1, 5).every(n => Number(n) <= 255) && Number(m[5]) >= 1 && Number(m[5]) <= 32;
                    }

                    page: root
                    visible: manual.on
                    label: root.tr("IP address and subnet prefix length")
                    hint: "192.168.1.20/24"
                    wrong: text !== "" && !good
                }
                Field {
                    id: gateway

                    readonly property bool good: root.isAddress(text.trim())

                    page: root
                    visible: manual.on
                    label: root.tr("Gateway")
                    hint: "192.168.1.1"
                    wrong: text !== "" && !good
                }
                Field {
                    id: dns

                    readonly property var list: text.split(/[,; ]+/).filter(d => d !== "")
                    readonly property bool good: list.every(root.isAddress)

                    page: root
                    visible: manual.on
                    label: root.tr("DNS servers")
                    hint: "9.9.9.9, 1.1.1.1"
                    wrong: !good
                }
                ErrorLabel {
                    page: root
                    width: parent.width
                    text: root.saveError
                }
                Row {
                    spacing: 8

                    PushButton {
                        page: root
                        primary: true
                        enabled: !manual.on || ip.good && (gateway.text === "" || gateway.good) && dns.good
                        text: root.tr("Save")
                        onClicked: {
                            if (!enabled)
                                return;
                            root.saveError = "";
                            root.net.writeAddress(root.uuid, manual.on ? {
                                method: "manual",
                                address: ip.text.trim(),
                                gateway: gateway.text.trim(),
                                dns: dns.list.join(",")
                            } : {
                                method: "auto"
                            }, r => {
                                if (r.success)
                                    root.readAddress();
                                else
                                    root.saveError = root.tr("The settings could not be saved. Check the values.");
                            });
                        }
                    }
                    PushButton {
                        page: root
                        text: root.tr("Cancel")
                        onClicked: root.editing = false
                    }
                }
            }
        }
    }

    Card {
        page: root
        visible: facts.list.length > 0

        Column {
            id: facts

            readonly property var list: !root.card ? [] : [
                [root.tr("SSID:"), root.ap?.ssid],
                [root.tr("Security type:"), root.ap ? root.ap.security || root.tr("Open") : ""],
                [root.tr("Network band:"), root.ap?.band],
                [root.tr("Signal strength:"), root.ap ? `${root.ap.strength} %` : ""],
                [root.tr("Link speed:"), root.card.connected ? root.speedText(root.card.speed) : ""],
                [root.tr("IPv4 address:"), root.card.ip],
                [root.tr("Subnet mask:"), root.card.subnet],
                [root.tr("IPv4 default gateway:"), root.card.gateway],
                [root.tr("IPv4 DNS servers:"), root.card.dns.join("\n")],
                [root.tr("IPv6 address:"), root.card.ipv6],
                [root.tr("Physical address (MAC):"), root.card.mac],
                [root.tr("Adapter:"), root.card.id]
            ].filter(f => f[1])

            width: parent.width
            spacing: 10

            Repeater {
                model: facts.list

                Item {
                    id: fact

                    required property var modelData

                    width: facts.width
                    height: value.height

                    Label {
                        page: root
                        text: fact.modelData[0]
                    }
                    Label {
                        id: value

                        page: root
                        x: 220
                        width: parent.width - x - 110
                        text: fact.modelData[1]
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        PushButton {
            anchors.right: parent.right
            page: root
            text: root.tr("Copy")
            onClicked: {
                copier.text = facts.list.map(f => `${f[0]}\t${String(f[1]).replace(/\n/g, ", ")}`).join("\n");
                copier.selectAll();
                copier.copy();
            }
        }
    }

    NetworkExtras {
        page: root
        uuid: root.uuid
        card: root.kind === "ethernet" ? root.card?.id ?? "" : ""
    }

    // Text into the clipboard without a program of its own
    TextEdit {
        id: copier

        visible: false
        textFormat: TextEdit.PlainText

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }

    function isAddress(text: string): bool {
        const parts = text.split(".");
        return parts.length === 4 && parts.every(p => /^\d{1,3}$/.test(p) && Number(p) <= 255) || /^[0-9a-fA-F:]+:[0-9a-fA-F:]*$/.test(text);
    }
}
