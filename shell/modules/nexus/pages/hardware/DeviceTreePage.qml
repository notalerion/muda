// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var tree: SettingsKit.services?.devices?.tree ?? ({ computer: "", groups: [] })
    readonly property var words: ({
            sound: [Tr.tr("Sound"), "speaker"], battery: [Tr.tr("Batteries"), "battery_full"], bluetooth: [Tr.tr("Bluetooth"), "bluetooth"], camera: [Tr.tr("Cameras"), "camera"],
            disk: [Tr.tr("Disks"), "hard_drive"], display: [Tr.tr("Graphics"), "monitor"], hid: [Tr.tr("Other input"), "devices_other"], keyboard: [Tr.tr("Keyboards"), "keyboard"],
            mouse: [Tr.tr("Mice and touchpads"), "mouse"], monitor: [Tr.tr("Screens"), "monitor"], network: [Tr.tr("Network"), "settings_ethernet"], printer: [Tr.tr("Printers"), "print"],
            processor: [Tr.tr("Processor"), "memory"], storage: [Tr.tr("Storage controllers"), "storage"], system: [Tr.tr("System"), "computer"], usb: [Tr.tr("USB"), "usb"]
        })
    property var openKinds: []

    title: Tr.tr("Device list")
    isSubPage: true

    Component.onCompleted: SettingsKit.services?.devices?.readTree()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: root.tree.computer || Tr.tr("Reading...")
        }

        Repeater {
            model: root.tree.groups

            ColumnLayout {
                id: group

                required property var modelData
                required property int index
                readonly property var word: root.words[group.modelData.kind] ?? [group.modelData.kind, ""]
                readonly property bool open: root.openKinds.includes(group.modelData.kind)

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: group.index === 0
                    last: group.index === root.tree.groups.length - 1 && !group.open
                    icon: group.word[1]
                    text: group.word[0]
                    subtext: group.modelData.devices.length === 1 ? group.modelData.devices[0].name : Tr.tr("%1 devices").arg(group.modelData.devices.length)
                    trailingIcon: group.open ? "keyboard_arrow_up" : "keyboard_arrow_down"
                    onClicked: root.openKinds = group.open ? root.openKinds.filter(k => k !== group.modelData.kind) : [...root.openKinds, group.modelData.kind]
                }

                Repeater {
                    model: group.open ? group.modelData.devices : []

                    InfoRow {
                        required property var modelData

                        label: modelData.name
                        subtext: [modelData.maker, [modelData.bus.toUpperCase(), modelData.place].filter(Boolean).join(" ")].filter(Boolean).join(", ")
                        value: modelData.driver
                    }
                }
            }
        }
    }
}
