// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../.."

// One network inside a list: strength, lock and name; open it to connect
Item {
    id: root

    property var page: null
    property var item: null
    readonly property var net: root.page?.services?.network ?? null
    readonly property string ssid: String(root.item?.ssid ?? "")
    readonly property bool active: Boolean(root.item?.active)
    readonly property bool busy: Boolean(root.item?.connecting)
    readonly property string error: root.net?.connectErrorSsid === root.ssid ? String(root.net?.connectError ?? "") : ""
    property bool open: false
    property bool asksKey: false

    function connectNow(): void {
        root.net.clearError();
        if (root.item.secured && !root.item.known && !root.item.enterprise && !root.asksKey) {
            root.asksKey = true;
            key.input.forceActiveFocus();
            return;
        }
        if (root.asksKey && key.text.length < 8)
            return;
        const word = key.text;
        key.text = "";
        root.net.connect(root.ssid, word);
    }

    // Another network can come to this place of the list
    onSsidChanged: {
        key.text = "";
        root.asksKey = false;
        root.open = false;
    }
    onActiveChanged: {
        root.asksKey = false;
        key.text = "";
    }
    onErrorChanged: {
        if (root.error === "")
            return;
        root.open = true;
        root.asksKey = root.net.connectErrorKind === "password";
    }

    width: parent?.width ?? 0
    height: 56 + (root.open ? body.height + 14 : 0)

    Rectangle {
        width: parent.width
        height: 1
        color: root.page?.kit?.dividerColor ?? "#323232"
    }
    Rectangle {
        y: 1
        width: parent.width
        height: 55
        color: area.containsMouse ? (root.page?.kit?.rowHover ?? "#08ffffff") : "transparent"
    }
    // As in the quick settings: weak bars behind the strong ones, and a lock
    FluentIcon {
        x: 56
        y: 16
        icon: "wifi-1"
        implicitSize: 24
        color: root.page?.kit?.subfg ?? "#c5c5c5"
        opacity: 0.4
    }
    FluentIcon {
        x: 56
        y: 16
        icon: WIcons.wifiIconForStrength(Number(root.item?.strength ?? 0))
        implicitSize: 24
        color: root.page?.kit?.fg ?? "#ffffff"
    }
    FluentIcon {
        x: 69
        y: 29
        visible: Boolean(root.item?.secured)
        icon: "lock-closed"
        filled: true
        implicitSize: 12
        color: root.page?.kit?.fg ?? "#ffffff"
    }
    Column {
        x: 96
        y: 28 - height / 2
        width: parent.width - x - 60

        Label {
            page: root.page
            width: parent.width
            text: root.ssid
            textFormat: Text.PlainText
        }
        Label {
            page: root.page
            width: parent.width
            soft: true
            font.pixelSize: 12
            text: root.busy ? root.page.tr("Connecting...") : root.active ? (root.item.secured ? root.page.tr("Connected, secured") : root.page.tr("Connected, open")) : `${root.item?.secured ? root.page?.tr("Secured") : root.page?.tr("Open")}, ${root.item?.band}`
        }
    }
    MouseArea {
        id: area

        width: parent.width
        height: 56
        hoverEnabled: true
        onClicked: root.open = !root.open
    }

    Column {
        id: body

        x: 96
        y: 56
        width: Math.min(420, parent.width - x - 16)
        visible: root.open
        spacing: 10

        ErrorLabel {
            page: root.page
            width: parent.width
            text: root.busy ? "" : root.error
        }
        Label {
            page: root.page
            width: parent.width
            visible: text !== ""
            wrapMode: Text.Wrap
            text: root.net?.repairing ? root.net.repairText : root.active ? root.net?.repaired ?? "" : ""
        }
        PushButton {
            page: root.page
            visible: root.error !== "" && !root.busy && root.net.connectFix !== ""
            text: root.net?.connectFix ?? ""
            onClicked: root.net.fixConnect()
        }
        PushButton {
            page: root.page
            visible: root.active && Boolean(root.net?.portal)
            primary: true
            enabled: !root.net?.portalOpen
            text: root.page?.tr("Open sign-in page") ?? ""
            onClicked: root.net.openPortal()
        }
        Field {
            id: key

            page: root.page
            visible: root.asksKey && !root.busy && !root.active
            width: parent.width
            secret: true
            label: root.page?.tr("Enter the network security key") ?? ""
            onAccepted: root.connectNow()
        }
        Row {
            spacing: 8
            visible: !root.busy

            PushButton {
                page: root.page
                primary: !root.active
                enabled: !root.asksKey || key.text.length >= 8
                text: root.active ? root.page.tr("Disconnect") : root.page?.tr("Connect") ?? ""
                onClicked: {
                    if (root.active)
                        root.net.disconnect();
                    else if (enabled)
                        root.connectNow();
                }
            }
            PushButton {
                page: root.page
                visible: Boolean(root.item?.known) && !root.asksKey
                text: root.page?.tr("Forget") ?? ""
                onClicked: root.net.forget(root.ssid)
            }
            PushButton {
                page: root.page
                visible: root.asksKey
                text: root.page?.tr("Cancel") ?? ""
                onClicked: {
                    root.net.clearError();
                    root.asksKey = false;
                }
            }
        }
    }
}
