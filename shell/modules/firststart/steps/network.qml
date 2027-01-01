// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look
import qs.pieces

Item {
    id: page

    required property FirstStart start
    readonly property var net: page.start.all.network
    property string asked: ""

    Component.onCompleted: page.net.watch(true)
    Component.onDestruction: page.net.watch(false)

    LookText {
        id: state

        width: parent.width
        soft: true
        text: page.net.connected ? (page.net.type === "ethernet" ? Tr.tr("Connected by cable") : Tr.tr("Connected to %1").arg(page.net.ssid)) : !page.net.wifiAvailable ? Tr.tr("This computer has no Wi-Fi. Plug in a cable.") : page.net.wifiEnabled ? Tr.tr("Not connected") : Tr.tr("Wi-Fi is off")
    }
    LookButton {
        visible: page.net.wifiAvailable && !page.net.wifiEnabled
        anchors.top: state.bottom
        anchors.topMargin: 10
        text: Tr.tr("Turn on Wi-Fi")
        onClicked: page.net.setWifi(true)
    }
    LookList {
        anchors.fill: parent
        anchors.topMargin: state.height + 12
        currentIndex: -1
        model: KeyedRows {
            objectProp: "ssid"
            rows: page.net.networks
        }

        delegate: LookRow {
            id: near

            required property var modelData
            readonly property bool asks: page.asked === near.modelData.ssid
            readonly property bool failed: page.net.connectErrorSsid === near.modelData.ssid && page.net.connectError !== ""

            width: ListView.view.width
            marks: near.modelData.active
            chosen: near.modelData.active
            title: near.modelData.ssid
            sub: near.failed ? page.net.connectError : near.modelData.connecting ? Tr.tr("Connecting...") : near.modelData.active ? Tr.tr("Connected") : near.modelData.secured ? Tr.tr("Secured") : Tr.tr("Open: others nearby can read along")
            onClicked: {
                if (near.modelData.active)
                    return;
                if (near.modelData.needsKey)
                    page.asked = near.asks ? "" : near.modelData.ssid;
                else
                    page.net.connect(near.modelData.ssid, "", true);
            }

            LookField {
                id: word

                visible: near.asks
                implicitWidth: 220
                secret: true
                hint: Tr.tr("Password")
                onVisibleChanged: {
                    if (visible)
                        input.forceActiveFocus();
                }
                onAccepted: join.clicked()
            }
            LookButton {
                id: join

                visible: near.asks
                primary: true
                text: Tr.tr("Connect")
                onClicked: {
                    page.net.connect(near.modelData.ssid, word.text, true);
                    word.clear();
                    page.asked = "";
                }
            }
        }
    }
}
