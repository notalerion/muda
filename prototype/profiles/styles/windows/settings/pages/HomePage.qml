// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property bool twoColumns: root.width >= 760
    readonly property real half: root.twoColumns ? (root.width - 8) / 2 : root.width
    readonly property var audio: root.services?.audio ?? null
    readonly property var output: (root.audio?.sinks ?? []).find(s => s.isDefault) ?? null
    readonly property var devices: (root.services?.bluetooth?.devices ?? []).filter(d => d.paired || d.connected).slice(0, 4)

    DeviceHeader { page: root }

    Grid {
        columns: root.twoColumns ? 2 : 1
        spacing: 8

        HomeCard {
            id: settingsCard

            page: root
            width: root.half
            height: root.twoColumns ? Math.max(needed, devicesCard.needed) : needed
            title: root.tr("Recommended settings")
            sub: root.tr("Recent and commonly used settings")

            HomeRow {
                page: root
                icon: "volume_up"
                title: root.tr("Sound")
                value: root.audio?.muted ? root.tr("Muted") : root.output ? Math.round(root.audio.volume * 100) + "%" : ""
                onOpened: root.go(1024, -1)
            }
            HomeRow {
                page: root
                icon: "monitor"
                title: root.tr("Display")
                value: root.sys?.screens.length > 1 ? root.tr("%1 displays").arg(root.sys.screens.length) : ""
                onOpened: root.go(1020, -1)
            }
            HomeRow {
                page: root
                icon: "notifications"
                title: root.tr("Notifications")
                value: root.services?.notifications?.dnd ? root.tr("Do not disturb") : ""
                onOpened: root.go(1026, -1)
            }
            HomeRow {
                page: root
                icon: "apps"
                title: root.tr("Installed apps")
                onOpened: root.go(1040, -1)
            }
        }

        HomeCard {
            id: devicesCard

            page: root
            width: root.half
            height: root.twoColumns ? Math.max(needed, settingsCard.needed) : needed
            title: root.tr("Bluetooth devices")
            sub: root.tr("Manage, add, and remove devices")

            Repeater {
                model: root.devices

                HomeRow {
                    id: device

                    required property var modelData

                    page: root
                    icon: "bluetooth"
                    picture: root.devicePicture(`${device.modelData.icon} ${device.modelData.name}`, "")
                    title: device.modelData.name
                    value: device.modelData.connected ? (device.modelData.battery >= 0 ? Math.round(device.modelData.battery * 100) + "%" : root.tr("Connected")) : root.tr("Not connected")
                    onOpened: root.go(1002, -1)
                }
            }
            Label {
                page: root
                visible: root.devices.length === 0
                height: 44
                verticalAlignment: Text.AlignVCenter
                text: !root.services?.bluetooth?.available ? root.tr("No Bluetooth adapter") : !root.services.bluetooth.enabled ? root.tr("Bluetooth is off") : root.tr("No devices yet")
                soft: true
            }
            Item {
                width: 1
                height: 8
            }
            PushButton {
                page: root
                text: root.tr("View all devices")
                onClicked: root.go(1002, -1)
            }
        }
    }

    Item {
        width: 1
        height: 0
    }

    Heading {
        page: root
        topPadding: 10
        text: root.tr("Personalize your device")
    }
    ThemeCard { page: root }
    LinkRow {
        page: root
        icon: "palette"
        title: root.tr("Browse more backgrounds, colors, and themes")
        onOpened: root.go(1004, -1)
    }
}
