// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var net: root.services?.network ?? null

    Component.onCompleted: root.net?.refreshVpn()

    Expander {
        id: adding

        page: root
        icon: "plus"
        title: root.tr("Add VPN")
        sub: root.tr("WireGuard, Tailscale, NetBird, WARP or your own commands")

        InnerRow {
            page: root
            height: form.height + 32

            Column {
                id: form

                property string provider: "wireguard"
                readonly property bool own: provider === ""
                readonly property bool good: own ? name.text.trim() !== "" && start.text.trim() !== "" && stop.text.trim() !== "" : provider !== "wireguard" || card.text.trim() !== ""

                x: 58
                y: 16
                spacing: 12

                Label {
                    page: root
                    text: root.tr("VPN provider")
                }
                Row {
                    spacing: 8

                    Repeater {
                        model: [["wireguard", "WireGuard"], ["tailscale", "Tailscale"], ["netbird", "NetBird"], ["warp", "WARP"], ["", root.tr("Other")]]

                        PushButton {
                            required property var modelData

                            page: root
                            primary: form.provider === modelData[0]
                            text: modelData[1]
                            onClicked: form.provider = modelData[0]
                        }
                    }
                }
                Field {
                    id: name

                    page: root
                    label: root.tr("Connection name")
                }
                Field {
                    id: card

                    page: root
                    visible: form.provider === "wireguard" || form.own
                    label: root.tr("Network interface")
                    hint: "wg0"
                }
                Field {
                    id: start

                    page: root
                    visible: form.own
                    width: 420
                    label: root.tr("Command that connects")
                }
                Field {
                    id: stop

                    page: root
                    visible: form.own
                    width: 420
                    label: root.tr("Command that disconnects")
                }
                Row {
                    spacing: 8

                    PushButton {
                        page: root
                        primary: true
                        enabled: form.good
                        text: root.tr("Save")
                        onClicked: {
                            const words = t => t.trim() === "" ? [] : t.trim().split(/\s+/);
                            root.net.addVpn({
                                name: form.provider || name.text.trim(),
                                displayName: name.text.trim() || form.provider,
                                interface: card.visible ? card.text.trim() : "",
                                connectCmd: form.own ? words(start.text) : [],
                                disconnectCmd: form.own ? words(stop.text) : []
                            });
                            for (const f of [name, card, start, stop])
                                f.text = "";
                            adding.open = false;
                        }
                    }
                    PushButton {
                        page: root
                        text: root.tr("Cancel")
                        onClicked: adding.open = false
                    }
                }
            }
        }
    }

    LinkRow {
        id: importing

        property string answer: ""

        page: root
        arrow: false
        icon: "plus"
        title: root.tr("Import a file")
        sub: importing.answer || root.tr("WireGuard (.conf) or OpenVPN (.ovpn)")

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            text: root.tr("Select a file")
            onClicked: root.net.pickFile("vpn", path => root.net.importVpn(path, r => importing.answer = r.success ? root.tr("Added: %1").arg(r.name) : r.error))
        }
    }

    Repeater {
        model: KeyedRows {
            objectProp: "name"
            rows: root.net?.vpns ?? []
        }

        LinkRow {
            id: entry

            required property var modelData

            page: root
            arrow: false
            icon: "vpn"
            title: entry.modelData.name
            sub: entry.modelData.error || (entry.modelData.busy ? root.tr("Please wait...") : entry.modelData.connected ? root.tr("Connected") : entry.modelData.selected ? root.tr("Not connected") : root.tr("Not in use"))

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PushButton {
                    page: root
                    enabled: !entry.modelData.busy
                    text: !entry.modelData.selected ? root.tr("Use this one") : entry.modelData.connected ? root.tr("Disconnect") : root.tr("Connect")
                    onClicked: root.net.toggleVpn(entry.modelData.index)
                }
                PushButton {
                    page: root
                    text: root.tr("Remove")
                    onClicked: root.net.removeVpn(entry.modelData.index)
                }
            }
        }
    }
}
