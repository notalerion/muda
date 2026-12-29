// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Top: what is used now. Below: one card per kind of connection
Page {
    id: root

    readonly property var net: root.services?.network ?? null
    readonly property var card: (root.net?.cards ?? []).find(c => c.connected && c.kind === root.net.type) ?? null
    readonly property bool cable: (root.net?.cards ?? []).some(c => c.kind === "ethernet")

    Item {
        width: root.width
        height: 104

        Image {
            id: picture

            readonly property string own: root.net?.link === "ethernet" ? (root.kit?.devicePicture("computer") ?? "") : (root.kit?.devicePicture("router") ?? "")

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 64
            height: 64
            sourceSize.width: 128
            sourceSize.height: 128
            fillMode: Image.PreserveAspectFit
            source: picture.own || (root.kit?.navPicture("network") ?? "")
            opacity: root.net?.connected ? 1 : 0.4
        }

        Column {
            anchors.left: picture.right
            anchors.leftMargin: 24
            anchors.right: details.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                page: root
                width: parent.width
                font.pixelSize: 20
                font.weight: Font.DemiBold
                text: root.net?.link === "ethernet" ? root.tr("Ethernet") : root.net?.link === "wifi" ? (root.net.ssid || root.tr("Wi-Fi")) : root.net?.airplane ? root.tr("Airplane mode") : root.tr("Not connected")
                textFormat: Text.PlainText
            }

            Label {
                page: root
                width: parent.width
                soft: true
                text: !root.net?.connected ? (root.net?.wifiProblemText || root.tr("You aren't connected to any network")) : root.net.online ? root.tr("You're connected to the Internet") : root.net.internetText
            }
        }

        PushButton {
            id: details

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            page: root
            visible: root.card !== null
            text: root.tr("Properties")
            onClicked: root.go(root.card.kind === "wifi" ? 1032 : 1031, -1)
        }
    }

    LinkRow {
        page: root
        visible: Boolean(root.net?.portal)
        icon: "info"
        title: root.tr("Sign-in required")
        sub: root.tr("This network wants a sign-in on its page before the internet works.")
        arrow: false

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            primary: true
            enabled: !root.net?.portalOpen
            text: root.tr("Open sign-in page")
            onClicked: root.net.openPortal()
        }
    }
    // The body of the row opens the page, the switch only switches
    LinkRow {
        page: root
        icon: "wifi"
        title: root.tr("Wi-Fi")
        sub: root.net?.wifiProblemText || root.tr("Connect, manage known networks, metered network")
        onOpened: root.go(1030, -1)

        RowSwitch {
            page: root
            visible: ["", "off", "airplane"].includes(root.net?.wifiProblem ?? "")
            on: Boolean(root.net?.wifiEnabled)
            onMoved: v => root.net.setWifi(v)
        }
    }
    LinkRow {
        page: root
        visible: root.cable
        icon: "ethernet"
        title: root.tr("Ethernet")
        sub: root.net?.link === "ethernet" ? root.tr("Connected. Address, DNS settings, metered network") : (root.net?.cards ?? []).some(c => c.kind === "ethernet" && c.cable) ? root.tr("Not connected") : root.tr("The network cable is unplugged")
        onOpened: root.go(1031, -1)
    }
    LinkRow {
        page: root
        icon: "vpn"
        title: root.tr("VPN")
        sub: (root.net?.vpns ?? []).find(v => v.connected)?.name ?? root.tr("Add, connect, manage")
        onOpened: root.go(1034, -1)
    }
    LinkRow {
        page: root
        visible: Boolean(root.services?.hotspot?.available)
        icon: "hotspot"
        title: root.tr("Mobile hotspot")
        sub: root.services?.hotspot?.error || root.tr("Share your internet connection")
        onOpened: root.go(1036, -1)

        RowSwitch {
            page: root
            // A Wi-Fi in use would be cut: its page says so first
            visible: Boolean(root.services?.hotspot?.radio) && !root.services.hotspot.leaves
            enabled: !root.services?.hotspot?.busy
            on: Boolean(root.services?.hotspot?.on)
            onMoved: v => root.services.hotspot.setOn(v)
        }
    }
    LinkRow {
        page: root
        icon: "phone"
        title: root.tr("Mobile & dial-up")
        sub: (root.net?.dialUps ?? []).find(d => d.active)?.name ?? root.tr("Phone or modem by USB, PPPoE")
        onOpened: root.go(1037, -1)
    }
    SwitchRow {
        page: root
        icon: "airplane"
        title: root.tr("Airplane mode")
        sub: root.tr("Stop all wireless communication")
        on: Boolean(root.net?.airplane)
        onMoved: v => root.net.setAirplane(v)
    }
}
