// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var net: root.services?.network ?? null

    Component.onCompleted: {
        root.net?.clearError();
        root.net?.watch(true);
    }
    Component.onDestruction: root.net?.watch(false)

    SwitchRow {
        page: root
        icon: "wifi"
        title: root.tr("Wi-Fi")
        enabled: ["", "off", "airplane"].includes(root.net?.wifiProblem ?? "")
        sub: enabled ? "" : root.net.wifiProblemText
        on: Boolean(root.net?.wifiEnabled)
        onMoved: v => root.net.setWifi(v)
    }
    LinkRow {
        page: root
        visible: Boolean(root.net?.ssid)
        icon: "info"
        title: `${root.net?.ssid} ${root.tr("properties")}`
        sub: root.net?.link === "wifi" ? root.net.internetText : root.tr("Connected")
        onOpened: root.go(1032, -1)
    }
    Expander {
        page: root
        open: true
        icon: "wifi"
        title: root.tr("Show available networks")
        value: root.net?.scanning ? root.tr("Searching...") : ""

        Repeater {
            model: KeyedRows {
                objectProp: "ssid"
                rows: root.net?.networks ?? []
            }

            NetworkRow {
                required property var modelData

                page: root
                item: modelData
            }
        }
        InnerRow {
            page: root
            visible: !(root.net?.networks?.length > 0)
            title: root.net?.wifiProblemText || (root.net?.scanning ? root.tr("Looking for networks...") : root.tr("No networks found"))
        }
    }
    LinkRow {
        page: root
        icon: "bookmark"
        title: root.tr("Manage known networks")
        sub: root.tr("Add, remove, and edit networks")
        onOpened: root.go(1033, -1)
    }
}
