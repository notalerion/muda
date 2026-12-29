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
            sound: Tr.tr("Sound"), battery: Tr.tr("Batteries"), bluetooth: Tr.tr("Bluetooth"), camera: Tr.tr("Cameras"), disk: Tr.tr("Disks"),
            display: Tr.tr("Graphics"), hid: Tr.tr("Other input"), keyboard: Tr.tr("Keyboards"), mouse: Tr.tr("Mice and touchpads"), monitor: Tr.tr("Screens"),
            network: Tr.tr("Network"), printer: Tr.tr("Printers"), processor: Tr.tr("Processor"), storage: Tr.tr("Storage controllers"), system: Tr.tr("System"), usb: Tr.tr("USB")
        })
    property string openKind: ""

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
                readonly property bool open: root.openKind === group.modelData.kind

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: group.index === 0
                    last: group.index === root.tree.groups.length - 1 && !group.open
                    text: root.words[group.modelData.kind] ?? group.modelData.kind
                    subtext: group.modelData.devices.length === 1 ? group.modelData.devices[0].name : Tr.tr("%1 devices").arg(group.modelData.devices.length)
                    trailingIcon: group.open ? "keyboard_arrow_up" : "keyboard_arrow_down"
                    onClicked: root.openKind = group.open ? "" : group.modelData.kind
                }

                Repeater {
                    model: group.open ? group.modelData.devices : []

                    InfoRow {
                        required property var modelData

                        label: modelData.name
                        subtext: [modelData.maker, modelData.place].filter(Boolean).join(", ")
                        value: modelData.driver
                    }
                }
            }
        }
    }
}
