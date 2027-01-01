// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// Drives that can be taken out, and the way to printers, input, the device list and storage
PageBase {
    id: root

    readonly property var dev: SettingsKit.services?.devices ?? null
    readonly property var hw: SettingsKit.services?.hardware ?? null

    title: Tr.tr("Devices & storage")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: root.hw?.machine.name || Tr.tr("This computer")
        }

        ChoiceRow {
            visible: Boolean(root.hw?.fans.own)
            first: true
            icon: "speed"
            label: Tr.tr("Fan mode")
            subtext: Tr.tr("Quieter and cooler, or faster and louder")
            choices: root.hw?.fanChoices ?? []
            value: root.hw?.fans.mode ?? ""
            onPicked: value => root.hw.setFanMode(value)
        }

        NavRow {
            first: !root.hw?.fans.own
            icon: "mode_fan"
            text: Tr.tr("Fans and device support")
            subtext: root.hw?.knownText ?? ""
            onClicked: root.nState.openSubPage("hardware/MachinePage.qml")
        }

        NavRow {
            last: true
            icon: "backlight_high"
            text: Tr.tr("Lights")
            subtext: (root.hw?.lights.length ?? 0) > 0 ? root.hw.lights.map(l => Tr.tr(l.name)).join(", ") : Tr.tr("No light was found that can be set")
            onClicked: root.nState.openSubPage("hardware/LightsPage.qml")
        }

        SectionHeader {
            text: Tr.tr("Removable drives")
        }

        InfoRow {
            visible: drives.count === 0
            first: true
            label: root.dev?.available === false ? Tr.tr("Drives need the package udisks2, which is not there or does not run") : Tr.tr("No drive is plugged in")
            value: ""
        }

        Repeater {
            id: drives

            // Two rows for each: open, eject
            model: [].concat(...(root.dev?.drives ?? []).map(d => [...d.volumes.map(v => ({ drive: d, volume: v })), { drive: d, volume: null }]))

            RowButton {
                id: row

                required property var modelData
                required property int index

                first: row.index === 0
                icon: row.modelData.volume ? "folder" : "eject"
                text: row.modelData.volume ? root.dev.title(row.modelData.volume, row.modelData.drive) : Tr.tr("Eject %1").arg(row.modelData.drive.name)
                subtext: row.modelData.volume ? [root.dev.limitText({ volumes: [row.modelData.volume] }), row.modelData.volume.mount || SettingsKit.services.storage.size(row.modelData.volume.size)].filter(Boolean).join(" · ") : root.dev.ejecting === row.modelData.drive.id ? Tr.tr("Do not unplug it yet") : Tr.tr("Before you unplug it")
                disabled: root.dev.ejecting !== ""
                onClicked: row.modelData.volume ? root.dev.open(row.modelData.volume.device) : root.dev.eject(row.modelData.drive.id)
            }
        }

        ChoiceRow {
            last: true
            icon: "storage"
            label: Tr.tr("When a drive is plugged in")
            choices: [{ text: Tr.tr("Ask"), value: "ask" }, { text: Tr.tr("Open it"), value: "open" }, { text: Tr.tr("Do nothing"), value: "nothing" }]
            value: root.dev?.autoPlay ?? "ask"
            onPicked: value => root.dev.setAutoPlay(value)
        }

        SectionHeader {
            text: Tr.tr("More")
        }

        NavRow {
            first: true
            icon: "print"
            text: Tr.tr("Printers")
            subtext: Tr.tr("Add, queue, test page")
            onClicked: root.nState.openSubPage("hardware/PrintersPage.qml")
        }

        NavRow {
            icon: "mouse"
            text: Tr.tr("Mouse, touchpad, keyboard and pen")
            subtext: Tr.tr("Speed, scrolling, buttons, gestures")
            onClicked: root.nState.openSubPage("hardware/InputPage.qml")
        }

        NavRow {
            visible: SettingsKit.services?.deviceKeys?.available ?? false
            icon: "keyboard"
            text: Tr.tr("Special keys")
            subtext: Tr.tr("What each key does, new keys, layout of each keyboard")
            onClicked: root.nState.openSubPage("hardware/SpecialKeysPage.qml")
        }

        NavRow {
            icon: "memory"
            text: Tr.tr("Device list")
            subtext: Tr.tr("What this computer has, and the drivers")
            onClicked: root.nState.openSubPage("hardware/DeviceTreePage.qml")
        }

        NavRow {
            icon: "sports_esports"
            text: Tr.tr("Game controllers")
            subtext: Tr.tr("Battery, test of sticks, buttons and vibration")
            onClicked: root.nState.openSubPage("hardware/ControllersPage.qml")
        }

        NavRow {
            icon: "videocam"
            text: Tr.tr("Camera")
            subtext: Tr.tr("See yourself before a call")
            onClicked: root.nState.openSubPage("hardware/CameraPage.qml")
        }

        NavRow {
            icon: "pie_chart"
            text: Tr.tr("Storage")
            subtext: Tr.tr("What takes the space, temporary files")
            onClicked: root.nState.openSubPage("hardware/StoragePage.qml")
        }

        NavRow {
            last: true
            icon: "hard_drive"
            text: Tr.tr("Disks")
            subtext: Tr.tr("Volumes: open, close, name, at every start")
            onClicked: root.nState.openSubPage("hardware/DisksPage.qml")
        }
    }
}
