// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Everything about the network on one page: what is used, Wi-Fi, cards, saved networks, VPN
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var net: root.services?.network ?? null
    readonly property bool hasWifi: !["service", "adapter"].includes(root.net?.wifiProblem ?? "")
    property string asking: ""
    property string editing: ""
    property string vpnKind: ""
    property bool adding: false
    property bool busy: false
    property string addError: ""
    property string saveError: ""

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function connectTo(n: var): void {
        root.net.clearError();
        if (n.secured && !n.known && !n.enterprise)
            root.asking = root.asking === n.ssid ? "" : n.ssid;
        else
            root.net.connect(n.ssid, "");
    }

    function isAddress(text: string): bool {
        const parts = text.split(".");
        return parts.length === 4 && parts.every(p => /^\d{1,3}$/.test(p) && Number(p) <= 255) || /^[0-9a-fA-F:]+:[0-9a-fA-F:]*$/.test(text);
    }

    Component.onCompleted: {
        root.net?.clearError();
        root.net?.watch(true);
        root.net?.refreshVpn();
    }
    Component.onDestruction: root.net?.watch(false)

    Connections {
        target: root.net

        function onConnectErrorKindChanged(): void {
            if (root.net.connectErrorKind === "password")
                root.asking = root.net.connectErrorSsid;
        }

        function onSsidChanged(): void {
            if (root.net.ssid === root.asking)
                root.asking = "";
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Now")

        Line {
            kit: root.kit
            icon: root.net?.airplane && !root.net.connected ? "airplane" : !root.net?.connected ? "network_off" : !root.net.online ? "network_limited" : root.net.type === "ethernet" ? "ethernet" : "wifi"
            title: !root.net?.connected ? root.tr("Not connected") : root.net.type === "ethernet" ? root.tr("Cable") : root.net.ssid
            sub: root.net?.connected ? root.net.internetText : root.net?.wifiProblemText ?? ""
            actions: root.net?.portal ? [{ text: root.tr("Open sign-in page"), off: root.net.portalOpen, run: () => root.net.openPortal() }] : []
        }
        Toggle {
            kit: root.kit
            title: root.tr("Airplane mode")
            sub: root.tr("Turns Wi-Fi and Bluetooth off")
            on: Boolean(root.net?.airplane)
            onMoved: v => root.net.setAirplane(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Wi-Fi")

        Toggle {
            kit: root.kit
            enabled: root.hasWifi && root.net?.wifiProblem !== "switch"
            title: root.tr("Wi-Fi")
            sub: root.net?.wifiProblemText || (root.net?.scanning ? root.tr("Looking for networks...") : "")
            on: Boolean(root.net?.wifiEnabled)
            onMoved: v => root.net.setWifi(v)
        }

        Repeater {
            model: root.net?.networks?.length ?? 0

            Column {
                id: entry

                required property int index
                readonly property var n: root.net?.networks[entry.index] ?? ({})
                readonly property string error: root.net?.connectErrorSsid === entry.n.ssid ? root.net.connectError : ""

                width: parent.width

                Line {
                    kit: root.kit
                    icon: entry.n.secured ? "lock" : "wifi"
                    clickable: !entry.n.active && !entry.n.connecting
                    title: entry.n.ssid ?? ""
                    bad: entry.error !== ""
                    sub: entry.error || (entry.n.connecting ? (root.net.repairText || root.tr("Connecting...")) : entry.n.active ? (root.net.repaired || root.tr("Connected")) : entry.n.known ? root.tr("Saved") : "")
                    value: `${entry.n.strength ?? 0} %`
                    actions: [
                        ...(entry.error !== "" && root.net.connectFix !== "" ? [{ text: root.net.connectFix, run: () => root.net.fixConnect() }] : []),
                        ...(entry.n.known ? [{ text: root.tr("Forget"), run: () => root.net.forget(entry.n.ssid) }] : []),
                        ...(entry.n.active ? [{ text: root.tr("Disconnect"), run: () => root.net.disconnect() }] : [])
                    ]
                    onClicked: root.connectTo(entry.n)
                }
                Entry {
                    id: key

                    kit: root.kit
                    visible: root.asking !== "" && root.asking === entry.n.ssid && !entry.n.connecting
                    title: root.tr("Password, then Enter")
                    secret: true
                    onVisibleChanged: {
                        key.text = "";
                        if (visible)
                            key.input.forceActiveFocus();
                    }
                    onAccepted: {
                        if (key.text.length < 8)
                            return;
                        const word = key.text;
                        key.text = "";
                        root.net.connect(entry.n.ssid, word);
                    }
                }
            }
        }

        Line {
            kit: root.kit
            visible: root.net?.wifiProblem === "" && !root.adding
            icon: "plus"
            clickable: true
            title: root.tr("Add a network by its name")
            onClicked: {
                root.addError = "";
                root.adding = true;
            }
        }
        Column {
            width: parent.width
            visible: root.adding

            Entry {
                id: newName

                kit: root.kit
                title: root.tr("Network name")
            }
            Entry {
                id: newKey

                kit: root.kit
                title: root.tr("Password")
                hint: root.tr("Empty for an open network")
                secret: true
                wrong: text !== "" && text.length < 8
            }
            Line {
                kit: root.kit
                title: root.busy ? root.tr("Connecting...") : ""
                sub: root.addError
                bad: true
                actions: [
                    {
                        text: root.tr("Cancel"),
                        run: () => {
                            newKey.text = "";
                            root.adding = false;
                        }
                    },
                    {
                        text: root.tr("Connect"),
                        off: root.busy || newName.text === "" || newKey.wrong,
                        run: () => {
                            const word = newKey.text;
                            newKey.text = "";
                            root.addError = "";
                            root.busy = true;
                            root.net.addNetwork(newName.text, word, word === "" ? "" : "wpa-psk", r => {
                                root.busy = false;
                                root.addError = r.error;
                                if (r.success)
                                    root.adding = false;
                            });
                        }
                    }
                ]
            }
        }
    }

    Repeater {
        model: root.net?.cards?.length ?? 0

        Group {
            id: card

            required property int index
            readonly property var c: root.net?.cards[card.index] ?? ({})

            kit: root.kit
            visible: card.c.kind === "ethernet" || Boolean(card.c.connected)
            title: `${card.c.kind === "ethernet" ? root.tr("Cable") : root.tr("Wi-Fi address")} ${card.c.id ?? ""}`

            Line {
                kit: root.kit
                title: card.c.connected ? root.tr("Connected") : card.c.connecting ? root.tr("Connecting...") : card.c.kind === "ethernet" && !card.c.cable ? root.tr("The cable is not plugged in") : root.tr("Not connected")
                sub: root.net?.connectErrorSsid === card.c.id ? root.net.connectError : root.net?.repairText || (card.c.connected && card.c.speed > 0 ? `${card.c.speed} Mbit/s` : "")
                bad: root.net?.connectErrorSsid === card.c.id
                actions: root.net?.connectErrorSsid === card.c.id && root.net.connectFix !== "" ? [{ text: root.net.connectFix, run: () => root.net.fixConnect() }] : card.c.connected || card.c.cable ? [{ text: card.c.connected ? root.tr("Disconnect") : root.tr("Connect"), run: () => root.net.setCard(card.c.id, !card.c.connected) }] : []
            }

            Repeater {
                model: [[root.tr("Address"), card.c.ip], [root.tr("Gateway"), card.c.gateway], ["DNS", (card.c.dns ?? []).join(", ")], ["IPv6", card.c.ipv6], ["MAC", card.c.mac]].filter(f => f[1])

                Line {
                    required property var modelData

                    kit: root.kit
                    height: 40
                    title: modelData[0]
                    value: modelData[1]
                }
            }

            Toggle {
                kit: root.kit
                visible: Boolean(card.c.uuid)
                title: root.tr("Connect automatically")
                on: Boolean(card.c.autoconnect)
                onMoved: v => root.net.setProfileAutoconnect(card.c.uuid, v)
            }
            Toggle {
                kit: root.kit
                visible: Boolean(card.c.uuid)
                title: root.tr("Metered")
                sub: root.tr("Apps use less data")
                on: card.c.meteredChoice === "yes" || card.c.meteredChoice === "unknown" && Boolean(card.c.metered)
                onMoved: v => root.net.setMetered(card.c.uuid, v ? "yes" : "no")
            }
            NetworkExtras {
                kit: root.kit
                net: root.net
                uuid: card.c.uuid ?? ""
                card: card.c.kind === "ethernet" ? card.c.id ?? "" : ""
            }
            Line {
                kit: root.kit
                visible: card.c.kind === "ethernet" && !card.c.uuid && Boolean(card.c.cable)
                title: root.tr("Sign-in")
                sub: root.tr("If the cable wants a user name")
                actions: [{ text: root.tr("Sign in"), run: () => root.net.signInCable(card.c.id) }]
            }
            Toggle {
                kit: root.kit
                visible: Boolean(card.c.uuid)
                title: root.tr("Fixed address")
                sub: root.tr("Off: the router gives one")
                on: form.manual
                onMoved: v => {
                    root.saveError = "";
                    if (v)
                        root.editing = card.c.uuid;
                    else
                        form.save({ method: "auto" });
                }
            }

            Column {
                id: form

                property bool manual: false

                function load(): void {
                    if (!card.c.uuid)
                        return;
                    root.net.readAddress(card.c.uuid, cfg => {
                        form.manual = cfg.method === "manual";
                        ip.text = cfg.address || (card.c.ip ? `${card.c.ip}/${card.c.prefix}` : "");
                        gateway.text = cfg.gateway || card.c.gateway;
                        dns.text = cfg.dns || card.c.dns.join(", ");
                    });
                }

                function save(cfg: var): void {
                    root.net.writeAddress(card.c.uuid, cfg, r => {
                        root.saveError = r.success ? "" : root.tr("Not saved. Check the values.");
                        if (r.success)
                            root.editing = "";
                        form.load();
                    });
                }

                readonly property string uuid: String(card.c.uuid ?? "")

                width: parent.width
                visible: form.uuid !== "" && (root.editing === form.uuid || form.manual)
                onUuidChanged: form.load()
                Component.onCompleted: form.load()

                Entry {
                    id: ip

                    kit: root.kit
                    title: root.tr("Address / prefix length")
                    hint: "192.168.1.20/24"
                    wrong: text !== "" && !(/\/([1-9]|[12]\d|3[0-2])$/.test(text.trim()) && root.isAddress(text.trim().split("/")[0]))
                }
                Entry {
                    id: gateway

                    kit: root.kit
                    title: root.tr("Gateway")
                    hint: "192.168.1.1"
                    wrong: text !== "" && !root.isAddress(text.trim())
                }
                Entry {
                    id: dns

                    readonly property var list: text.split(/[,; ]+/).filter(d => d !== "")

                    kit: root.kit
                    title: "DNS"
                    hint: "9.9.9.9, 1.1.1.1"
                    wrong: !list.every(root.isAddress)
                }
                Line {
                    kit: root.kit
                    sub: root.saveError
                    bad: true
                    actions: [
                        ...(form.manual ? [] : [{ text: root.tr("Cancel"), run: () => root.editing = "" }]),
                        {
                            text: root.tr("Save"),
                            off: ip.text === "" || ip.wrong || gateway.wrong || dns.wrong,
                            run: () => form.save({ method: "manual", address: ip.text.trim(), gateway: gateway.text.trim(), dns: dns.list.join(",") })
                        }
                    ]
                }
            }
        }
    }

    Group {
        kit: root.kit
        visible: (root.net?.known?.length ?? 0) > 0
        title: root.tr("Saved networks")

        Repeater {
            model: root.net?.known ?? []

            Line {
                id: saved

                required property var modelData

                kit: root.kit
                title: saved.modelData.ssid
                sub: saved.modelData.autoconnect ? root.tr("Connects by itself") : root.tr("Only when you choose it")
                actions: [
                    { text: saved.modelData.autoconnect ? root.tr("Not by itself") : root.tr("By itself"), run: () => root.net.setProfileAutoconnect(saved.modelData.uuid, !saved.modelData.autoconnect) },
                    { text: root.tr("Forget"), run: () => root.net.forget(saved.modelData.ssid) }
                ]
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.net?.hasModem || (root.net?.dialUps?.length ?? 0) > 0 || (root.net?.cards ?? []).some(c => c.kind === "ethernet")
        title: root.tr("Mobile and PPPoE")

        Repeater {
            model: root.net?.dialUps ?? []

            Line {
                id: dialUp

                required property var modelData

                kit: root.kit
                title: dialUp.modelData.name
                sub: dialUp.modelData.active ? root.tr("Connected") : root.tr("Not connected")
                actions: [
                    { text: root.tr("Remove"), run: () => root.net.removeDialUp(dialUp.modelData.uuid) },
                    { text: dialUp.modelData.active ? root.tr("Disconnect") : root.tr("Connect"), run: () => root.net.setDialUp(dialUp.modelData.uuid, !dialUp.modelData.active) }
                ]
            }
        }
        Choice {
            kit: root.kit
            title: root.tr("Add a connection")
            otherText: root.tr("Choose")
            value: dialForm.type
            choices: [{ text: root.tr("Mobile network"), value: "gsm" }, { text: "PPPoE", value: "pppoe" }]
            onPicked: v => dialForm.type = v
        }
        Column {
            id: dialForm

            property string type: ""
            property string error: ""
            property bool busy: false

            width: parent.width
            visible: dialForm.type !== ""

            Entry {
                id: dialApn

                kit: root.kit
                visible: dialForm.type === "gsm"
                title: "APN"
                hint: root.tr("Empty: found by itself")
            }
            Entry {
                id: dialUser

                kit: root.kit
                title: root.tr("User name")
            }
            Entry {
                id: dialWord

                kit: root.kit
                title: root.tr("Password")
                secret: true
            }
            Entry {
                id: dialPin

                kit: root.kit
                visible: dialForm.type === "gsm"
                title: root.tr("PIN of the SIM card")
                secret: true
                wrong: text !== "" && !/^\d{4,8}$/.test(text)
            }
            Line {
                kit: root.kit
                title: dialForm.busy ? root.tr("Connecting...") : ""
                sub: dialForm.error
                bad: true
                actions: [
                    { text: root.tr("Cancel"), run: () => dialForm.type = "" },
                    {
                        text: root.tr("Connect"),
                        off: dialForm.busy || dialPin.wrong || dialForm.type === "pppoe" && dialUser.text === "",
                        run: () => {
                            const pppoe = dialForm.type === "pppoe";
                            const data = {
                                type: dialForm.type,
                                card: pppoe ? (root.net.cards.find(c => c.kind === "ethernet")?.id ?? "") : "",
                                apn: dialApn.text.trim(),
                                user: dialUser.text.trim(),
                                password: dialWord.text,
                                pin: pppoe ? "" : dialPin.text
                            };
                            dialWord.text = "";
                            dialPin.text = "";
                            dialForm.busy = true;
                            dialForm.error = "";
                            root.net.dial(data, r => {
                                dialForm.busy = false;
                                dialForm.error = r.error;
                                if (r.success)
                                    dialForm.type = "";
                            });
                        }
                    }
                ]
            }
        }
    }

    Group {
        kit: root.kit
        title: "VPN"

        Line {
            id: importing

            property string answer: ""

            kit: root.kit
            title: root.tr("Import a file")
            sub: importing.answer || "WireGuard .conf, OpenVPN .ovpn"
            actions: [{ text: root.tr("Select"), run: () => root.net.pickFile("vpn", path => root.net.importVpn(path, r => importing.answer = r.success ? r.name : r.error)) }]
        }

        Repeater {
            model: root.net?.vpns ?? []

            Line {
                id: vpn

                required property var modelData

                kit: root.kit
                icon: "lock"
                title: vpn.modelData.name
                bad: Boolean(vpn.modelData.error)
                sub: vpn.modelData.error || (vpn.modelData.connected ? root.tr("Connected") : root.tr("Not connected"))
                actions: [
                    { text: root.tr("Remove"), off: vpn.modelData.busy, run: () => root.net.removeVpn(vpn.modelData.index) },
                    { text: !vpn.modelData.selected ? root.tr("Use this one") : vpn.modelData.connected ? root.tr("Disconnect") : root.tr("Connect"), off: vpn.modelData.busy, run: () => root.net.toggleVpn(vpn.modelData.index) }
                ]
            }
        }

        Choice {
            kit: root.kit
            title: root.tr("Add a VPN")
            otherText: root.tr("Choose")
            value: root.vpnKind
            choices: [["wireguard", "WireGuard"], ["tailscale", "Tailscale"], ["netbird", "NetBird"], ["warp", "WARP"], ["own", root.tr("Own commands")]].map(k => ({ text: k[1], value: k[0] }))
            onPicked: v => root.vpnKind = v
        }
        Column {
            id: vpnForm

            readonly property bool own: root.vpnKind === "own"

            width: parent.width
            visible: root.vpnKind !== ""

            Entry {
                id: vpnName

                kit: root.kit
                title: root.tr("Name")
            }
            Entry {
                id: vpnCard

                kit: root.kit
                visible: vpnForm.own || root.vpnKind === "wireguard"
                title: root.tr("Network interface")
                hint: "wg0"
            }
            Entry {
                id: vpnStart

                kit: root.kit
                visible: vpnForm.own
                title: root.tr("Command that connects")
            }
            Entry {
                id: vpnStop

                kit: root.kit
                visible: vpnForm.own
                title: root.tr("Command that disconnects")
            }
            Line {
                kit: root.kit
                actions: [
                    { text: root.tr("Cancel"), run: () => root.vpnKind = "" },
                    {
                        text: root.tr("Add"),
                        off: vpnForm.own ? [vpnName, vpnStart, vpnStop].some(f => f.text.trim() === "") : root.vpnKind === "wireguard" && vpnCard.text.trim() === "",
                        run: () => {
                            const words = t => t.trim() === "" ? [] : t.trim().split(/\s+/);
                            root.net.addVpn({
                                name: vpnForm.own ? vpnName.text.trim() : root.vpnKind,
                                displayName: vpnName.text.trim() || root.vpnKind,
                                interface: vpnCard.visible ? vpnCard.text.trim() : "",
                                connectCmd: vpnForm.own ? words(vpnStart.text) : [],
                                disconnectCmd: vpnForm.own ? words(vpnStop.text) : []
                            });
                            for (const f of [vpnName, vpnCard, vpnStart, vpnStop])
                                f.text = "";
                            root.vpnKind = "";
                        }
                    }
                ]
            }
        }
    }
}
