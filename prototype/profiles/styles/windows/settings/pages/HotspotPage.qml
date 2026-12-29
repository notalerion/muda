// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Network & internet > Mobile hotspot
Page {
    id: root

    readonly property var spot: root.services?.hotspot ?? null
    property bool shown: false

    // The password is read when asked for, and forgotten with the page
    Component.onDestruction: root.spot?.hide()

    SwitchRow {
        page: root
        icon: "hotspot"
        enabled: Boolean(root.spot?.available && root.spot?.radio) && !root.spot?.busy
        title: root.tr("Mobile hotspot")
        sub: !root.spot?.available ? root.tr("No Wi-Fi adapter that can be a hotspot") : !root.spot.radio ? root.tr("Wi-Fi is turned off") : root.spot.busy ? root.tr("Please wait...") : root.tr("Share my internet connection with other devices over Wi-Fi")
        on: Boolean(root.spot?.on)
        onMoved: on => root.spot.setOn(on)
    }
    Label {
        page: root
        width: root.width
        visible: Boolean(root.spot?.leaves)
        soft: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.tr("The adapter is connected to %1 and will leave it: it can't do both at once.").replace("%1", () => root.spot?.leaves ?? "")
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.spot?.error ?? ""
    }

    Expander {
        id: details

        page: root
        open: true
        icon: "info"
        title: root.tr("Properties")
        sub: root.tr("Network properties: name and password")

        InnerRow {
            page: root
            title: root.tr("Name")

            Label {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                soft: true
                textFormat: Text.PlainText
                text: root.spot?.name ?? ""
            }
        }
        InnerRow {
            page: root
            title: root.tr("Password")

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Label {
                    page: root
                    anchors.verticalCenter: parent.verticalCenter
                    soft: true
                    textFormat: Text.PlainText
                    text: root.shown ? (root.spot?.password || root.tr("Made when you turn it on")) : "••••••••"
                }
                PushButton {
                    page: root
                    text: root.shown ? root.tr("Hide") : root.tr("Show")
                    onClicked: {
                        root.shown = !root.shown;
                        if (root.shown)
                            root.spot?.reveal();
                        else
                            root.spot?.hide();
                    }
                }
            }
        }
        InnerRow {
            page: root

            PushButton {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                enabled: Boolean(root.spot?.available) && !root.spot?.busy
                text: root.tr("Edit")
                onClicked: {
                    if (!enabled)
                        return;
                    network.text = root.spot.name;
                    secret.text = "";
                    edit.open();
                }
            }
        }
    }

    Dialog {
        id: edit

        page: root
        title: root.tr("Edit network info")
        accept: root.tr("Save")
        ready: Boolean(root.spot?.goodName(network.text)) && (secret.text === "" || root.spot.goodPassword(secret.text))
        onAccepted: {
            root.shown = false;
            root.spot.change(network.text, secret.text);
            secret.text = "";
        }
        onClosed: secret.text = ""

        Field {
            id: network

            page: root
            width: parent.width
            label: root.tr("Network name")
        }
        Field {
            id: secret

            page: root
            width: parent.width
            secret: true
            wrong: text !== "" && !root.spot?.goodPassword(text)
            label: root.tr("Network password (at least 8 characters)")
            hint: root.tr("Leave empty to keep it")
        }
    }
}
