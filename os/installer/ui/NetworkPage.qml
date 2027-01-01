// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 10

    Choice {
        fixed: true
        visible: app.net !== "list"
        title: T.tr(({ searching: "Looking for networks…", none: "No Wi-Fi found", cable: "Connected by cable" })[app.net] ?? "")
        text: T.tr(({ searching: "This takes a few seconds.", none: "Use a cable or your phone by USB, or skip this step.", cable: "There is nothing to do here." })[app.net] ?? "")
        chosen: app.net === "cable"
    }
    Repeater {
        model: app.net === "list" ? app.networks.length : 0

        Choice {
            id: one

            required property int index
            readonly property var network: app.networks[one.index] ?? ({ name: "", secured: false, text: "" })
            readonly property string status: chosen ? app.joining : ""

            title: network.name
            text: T.tr(({ connecting: "Connecting…", wrong: "Wrong password. Type it again", failed: "It did not connect. Try again, or choose another", portal: "Connected. This network wants you to sign in on a page first", online: "Connected" })[status] ?? network.text)
            chosen: app.wifi === network.name
            mark: status === "wrong" || status === "failed" ? "!" : status === "connecting" ? "…" : "✓"
            onPicked: app.wifi = network.name

            Column {
                visible: one.chosen && (one.network.secured && one.status !== "online" || one.status === "portal")
                y: 10
                width: parent.width
                    spacing: 8

                Field {
                    id: secret

                    onVisibleChanged: if (visible) Qt.callLater(secret.input.forceActiveFocus)
                    visible: one.network.secured
                    label: T.tr("Password")
                    hint: T.tr("Keyboard: %1", app.keyboardName)
                    secret: true
                    value: app.wifiPassword
                    onTyped: t => {
                        app.wifiPassword = t;
                        app.joining = "";
                    }
                }
                Wrong { wrong: app.wrong; fields: ["wifi"] }
                Link {
                    visible: one.status === "portal"
                    text: T.tr("Open the page")
                    onClicked: Qt.openUrlExternally("http://detectportal.firefox.com/canonical.html")
                }
            }
        }
    }
}
