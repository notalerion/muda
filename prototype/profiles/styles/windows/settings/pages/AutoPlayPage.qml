// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var dev: root.services?.devices ?? null

    SwitchRow {
        page: root
        icon: "play_circle"
        title: root.tr("Use AutoPlay for all media and devices")
        on: root.dev?.autoPlay !== "nothing"
        onMoved: on => root.dev.setAutoPlay(on ? "ask" : "nothing")
    }
    ComboRow {
        page: root
        icon: "usb"
        title: root.tr("Removable drive")
        enabled: root.dev?.autoPlay !== "nothing"
        choices: [{ text: root.tr("Ask me every time"), value: "ask" }, { text: root.tr("Open folder to view files"), value: "open" }, { text: root.tr("Take no action"), value: "nothing" }]
        value: root.dev?.autoPlay ?? "ask"
        onPicked: value => root.dev.setAutoPlay(value)
    }
    SwitchRow {
        page: root
        icon: "storage"
        title: root.tr("Show drives on the desktop")
        sub: root.tr("While they are plugged in")
        on: Boolean(root.dev?.onDesktop)
        onMoved: on => root.dev.setOnDesktop(on)
    }
    Label {
        page: root
        visible: root.dev?.available === false
        topPadding: 12
        soft: true
        text: root.tr("Drives need the package udisks2, which is not there or does not run.")
    }
}
