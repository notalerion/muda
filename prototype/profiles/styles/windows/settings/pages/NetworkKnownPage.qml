// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var net: root.services?.network ?? null

    Expander {
        id: adding

        property string error: ""
        property bool busy: false

        page: root
        visible: root.net?.wifiProblem === ""
        icon: "plus"
        title: root.tr("Add a network")
        sub: root.tr("For networks that do not show their name")

        InnerRow {
            page: root
            height: form.height + 32

            Column {
                id: form

                x: 58
                y: 16
                spacing: 12

                Field {
                    id: name

                    page: root
                    label: root.tr("Network name")
                }
                InnerSecurity {
                    id: security

                    page: root
                }
                Field {
                    id: key

                    page: root
                    visible: security.value !== "" && security.value !== "wpa-eap"
                    secret: true
                    label: root.tr("Security key")
                    onAccepted: save.clicked()
                }
                ErrorLabel {
                    page: root
                    width: 420
                    text: adding.error
                }
                PushButton {
                    id: save

                    page: root
                    primary: true
                    enabled: !adding.busy && name.text !== "" && (["", "wpa-eap"].includes(security.value) || key.text.length >= 8)
                    text: adding.busy ? root.tr("Connecting...") : root.tr("Save")
                    onClicked: {
                        if (!enabled)
                            return;
                        if (security.value === "wpa-eap") {
                            root.net.signInHidden(name.text);
                            adding.open = false;
                            return;
                        }
                        const word = key.text;
                        key.text = "";
                        adding.error = "";
                        adding.busy = true;
                        root.net.addNetwork(name.text, word, security.value, r => {
                            adding.busy = false;
                            adding.error = r.error;
                            if (r.success) {
                                name.text = "";
                                adding.open = false;
                            }
                        });
                    }
                }
            }
        }
    }

    Repeater {
        model: KeyedRows {
            objectProp: "uuid"
            rows: root.net?.known ?? []
        }

        Column {
            id: saved

            required property var modelData
            property bool more: false

            spacing: root.spacing

            Expander {
                id: entry

                readonly property var modelData: saved.modelData

                page: root
                icon: "wifi"
                title: entry.modelData.ssid
                sub: (root.net?.networks ?? []).some(n => n.active && n.ssid === entry.modelData.ssid) ? root.tr("Connected") : ""

                InnerRow {
                    page: root
                    title: root.tr("Connect automatically when in range")

                    RowSwitch {
                        anchors.rightMargin: 16
                        page: root
                        on: entry.modelData.autoconnect
                        onMoved: v => root.net.setProfileAutoconnect(entry.modelData.uuid, v)
                    }
                }
                InnerRow {
                    page: root
                    title: root.tr("Sign-in, compatibility, proxy, sharing")

                    PushButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        text: saved.more ? root.tr("Hide") : root.tr("Show")
                        onClicked: saved.more = !saved.more
                    }
                }
                InnerRow {
                    page: root
                    title: root.tr("Remove this network and its password")

                    PushButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        text: root.tr("Forget")
                        onClicked: root.net.forget(entry.modelData.ssid)
                    }
                }
            }

            Loader {
                active: saved.more && entry.open
                visible: active
                sourceComponent: NetworkExtras {
                    page: root
                    uuid: saved.modelData.uuid
                }
            }
        }
    }

    Label {
        page: root
        visible: !(root.net?.known?.length > 0)
        topPadding: 16
        soft: true
        text: root.tr("No saved networks")
    }
}
