// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var bt: root.services?.bluetooth ?? null
    readonly property var mine: (root.bt?.devices ?? []).filter(d => d.paired || d.connected)
    readonly property var groups: {
        const kindOf = d => /mouse|keyboard|tablet|gaming/.test(d.icon) ? 0 : /audio|head/.test(d.icon) ? 1 : 2;
        return [root.tr("Input"), root.tr("Audio"), root.tr("Other devices")].map((title, i) => ({
                    title: title,
                    devices: root.mine.filter(d => kindOf(d) === i)
                })).filter(g => g.devices.length > 0);
    }
    property string openId: ""

    Component.onCompleted: root.bt?.clearError()

    SwitchRow {
        page: root
        icon: "bluetooth"
        title: root.tr("Bluetooth")
        enabled: Boolean(root.bt?.available) && !root.bt.busy
        sub: root.bt?.problem === "service" || root.bt?.problem === "adapter" ? root.bt.problemText : root.bt?.enabled ? `${root.tr("This computer is called")} "${root.bt.ownName}"` : root.tr("Turn on to use your devices")
        on: Boolean(root.bt?.enabled)
        onMoved: v => root.bt.setEnabled(v)
    }
    LinkRow {
        page: root
        arrow: false
        enabled: Boolean(root.bt?.enabled)
        icon: "plus"
        title: root.tr("Devices")
        sub: root.tr("Mouse, keyboard, pen, audio, displays and docks, and more")
        onOpened: root.go(1035, -1)

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            primary: true
            text: root.tr("Add device")
            onClicked: root.go(1035, -1)
        }
    }

    Repeater {
        model: root.groups

        Column {
            id: group

            required property var modelData

            width: root.width
            spacing: 4

            Heading {
                page: root
                text: group.modelData.title
            }
            Repeater {
                model: group.modelData.devices

                BluetoothRow {
                    required property var modelData

                    page: root
                    item: modelData
                    open: root.openId === modelData.id
                    onOpenRequested: on => root.openId = on ? modelData.id : ""
                }
            }
        }
    }

    Label {
        page: root
        visible: Boolean(root.bt?.enabled) && root.mine.length === 0
        topPadding: 16
        soft: true
        text: root.tr("No devices yet. Choose Add device to connect one.")
    }
}
