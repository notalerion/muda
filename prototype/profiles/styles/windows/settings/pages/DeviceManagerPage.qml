// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The tree of Device Manager; read only
Page {
    id: root

    readonly property var tree: root.services?.devices?.tree ?? ({ computer: "", groups: [] })
    readonly property var words: ({
            sound: [root.tr("Sound, video and game controllers"), "speaker", "speaker"],
            battery: [root.tr("Batteries"), "battery", ""],
            bluetooth: [root.tr("Bluetooth"), "bluetooth", "bluetooth"],
            camera: [root.tr("Cameras"), "camera", "camera"],
            disk: [root.tr("Disk drives"), "storage", "drive"],
            display: [root.tr("Display adapters"), "monitor", "monitor"],
            hid: [root.tr("Human Interface Devices"), "devices_other", ""],
            keyboard: [root.tr("Keyboards"), "keyboard", "keyboard"],
            mouse: [root.tr("Mice and other pointing devices"), "mouse", "mouse"],
            monitor: [root.tr("Monitors"), "monitor", "monitor"],
            network: [root.tr("Network adapters"), "ethernet", "router"],
            printer: [root.tr("Printers"), "printer", "printer"],
            processor: [root.tr("Processors"), "memory", ""],
            storage: [root.tr("Storage controllers"), "storage", ""],
            system: [root.tr("System devices"), "computer", "computer"],
            usb: [root.tr("Universal Serial Bus controllers"), "usb", "usb"]
        })
    property var openKinds: []
    property string picked: ""

    Component.onCompleted: root.services?.devices?.readTree()

    Card {
        page: root
        pad: 8

        Column {
            width: parent.width

            Item {
                width: parent.width
                height: 30

                SettingsMark {
                    page: root
                    x: 8
                    name: "computer"
                    picture: "computer"
                }
                Label {
                    page: root
                    x: 36
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tree.computer || root.tr("Reading...")
                }
            }

            Repeater {
                model: root.tree.groups

                Column {
                    id: group

                    required property var modelData
                    readonly property bool open: root.openKinds.includes(group.modelData.kind)
                    readonly property var word: root.words[group.modelData.kind] ?? [group.modelData.kind, "", ""]

                    width: parent.width

                    TreeRow {
                        page: root
                        level: 1
                        folder: true
                        open: group.open
                        icon: group.word[1]
                        picture: group.word[2]
                        text: group.word[0]
                        onClicked: root.openKinds = group.open ? root.openKinds.filter(k => k !== group.modelData.kind) : [...root.openKinds, group.modelData.kind]
                    }
                    Repeater {
                        model: group.open ? group.modelData.devices : []

                        Column {
                            id: device

                            required property var modelData
                            required property int index
                            readonly property string key: `${group.modelData.kind} ${device.index}`
                            readonly property bool on: root.picked === device.key

                            width: parent.width

                            TreeRow {
                                page: root
                                level: 2
                                icon: group.word[1]
                                picture: group.word[2]
                                text: device.modelData.name
                                marked: device.on
                                onClicked: root.picked = device.on ? "" : device.key
                            }
                            Label {
                                page: root
                                visible: device.on
                                x: 96
                                width: parent.width - x
                                bottomPadding: 8
                                soft: true
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                                text: [[root.tr("Manufacturer"), device.modelData.maker], [root.tr("Driver"), device.modelData.driver || root.tr("None")], [root.tr("Location"), [device.modelData.bus.toUpperCase(), device.modelData.place].filter(Boolean).join(" ")]].filter(l => l[1]).map(l => `${l[0]}: ${l[1]}`).join("\n")
                            }
                        }
                    }
                }
            }
        }
    }
}
