// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Connections that are dialled: a phone or modem with a SIM card, and PPPoE over the cable
Page {
    id: root

    readonly property var net: root.services?.network ?? null

    Expander {
        id: adding

        property bool busy: false
        property string error: ""
        property string type: "gsm"
        readonly property bool pppoe: adding.type === "pppoe"

        page: root
        icon: "plus"
        title: root.tr("Add a connection")
        sub: root.net?.hasModem ? root.tr("A mobile modem was found") : root.tr("A phone that shares its connection over USB works by itself, as Ethernet")

        InnerRow {
            page: root
            height: form.height + 32

            Column {
                id: form

                x: 58
                y: 16
                spacing: 12

                Row {
                    spacing: 8

                    Repeater {
                        model: [["gsm", root.tr("Mobile network")], ["pppoe", "PPPoE"]]

                        PushButton {
                            required property var modelData

                            page: root
                            primary: adding.type === modelData[0]
                            text: modelData[1]
                            onClicked: adding.type = modelData[0]
                        }
                    }
                }
                Field {
                    id: name

                    page: root
                    label: root.tr("Connection name")
                }
                Field {
                    id: apn

                    page: root
                    visible: !adding.pppoe
                    label: root.tr("Access point name (APN), empty: found by itself")
                    hint: "internet"
                }
                Field {
                    id: user

                    page: root
                    label: adding.pppoe ? root.tr("User name") : root.tr("User name, if the company gives one")
                }
                Field {
                    id: word

                    page: root
                    secret: true
                    label: root.tr("Password")
                }
                Field {
                    id: pin

                    page: root
                    visible: !adding.pppoe
                    secret: true
                    label: root.tr("PIN of the SIM card, if it has one")
                    wrong: text !== "" && !/^\d{4,8}$/.test(text)
                }
                ErrorLabel {
                    page: root
                    width: 420
                    text: adding.error
                }
                PushButton {
                    page: root
                    primary: true
                    enabled: !adding.busy && !pin.wrong && (!adding.pppoe || user.text !== "")
                    text: adding.busy ? root.tr("Connecting...") : root.tr("Connect")
                    onClicked: {
                        if (!enabled)
                            return;
                        adding.busy = true;
                        adding.error = "";
                        const data = {
                            type: adding.type,
                            name: name.text.trim(),
                            card: adding.pppoe ? (root.net.cards.find(c => c.kind === "ethernet")?.id ?? "") : "",
                            apn: apn.text.trim(),
                            user: user.text.trim(),
                            password: word.text,
                            pin: adding.pppoe ? "" : pin.text
                        };
                        word.text = "";
                        pin.text = "";
                        root.net.dial(data, r => {
                            adding.busy = false;
                            adding.error = r.error;
                            if (r.success)
                                adding.open = false;
                        });
                    }
                }
            }
        }
    }

    Repeater {
        model: root.net?.dialUps ?? []

        LinkRow {
            id: entry

            required property var modelData

            page: root
            arrow: false
            icon: entry.modelData.type === "pppoe" ? "ethernet" : "phone"
            title: entry.modelData.name
            sub: entry.modelData.active ? root.tr("Connected") : root.tr("Not connected")

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PushButton {
                    page: root
                    text: entry.modelData.active ? root.tr("Disconnect") : root.tr("Connect")
                    onClicked: root.net.setDialUp(entry.modelData.uuid, !entry.modelData.active)
                }
                PushButton {
                    page: root
                    text: root.tr("Remove")
                    onClicked: root.net.removeDialUp(entry.modelData.uuid)
                }
            }
        }
    }
}
