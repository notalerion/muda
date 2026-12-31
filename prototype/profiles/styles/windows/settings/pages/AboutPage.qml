// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Component.onCompleted: root.sys?.readSoftware()

    DeviceHeader { page: root }

    Specs {
        icon: "info"
        title: root.tr("Device specifications")
        list: [
            [root.tr("Device name"), root.sys?.hostName],
            [root.tr("Model"), root.sys?.device],
            [root.tr("Processor"), root.sys?.processor],
            [root.tr("Installed RAM"), root.sys?.memory],
            [root.tr("Graphics card"), root.sys?.graphics],
            [root.tr("Firmware"), root.sys?.firmware]
        ]
    }
    Item {
        width: root.width
        height: 44

        Row {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 20

            Label {
                page: root
                text: root.tr("Related links")
                font.weight: Font.DemiBold
            }
            Link {
                page: root
                text: root.tr("Computer name")
                onClicked: root.sys?.systemProperties("name")
            }
            Link {
                page: root
                text: root.tr("Advanced system settings")
                onClicked: root.sys?.systemProperties("advanced")
            }
        }
    }
    Specs {
        icon: "monitor"
        title: root.tr("Windows specifications")
        list: [
            [root.tr("Edition"), root.sys?.osName],
            [root.tr("Version"), root.sys?.osVersion],
            [root.tr("OS build"), root.sys?.osBuild],
            [root.tr("Kernel"), root.sys?.osBuild ? "" : root.sys?.kernel],
            [root.tr("Desktop version"), root.sys?.shellVersion]
        ]
    }

    Specs {
        icon: "apps"
        title: root.tr("Desktop software")
        sub: root.tr("Based on Caelestia and Quickshell")
        open: false
        list: root.sys?.software ?? []
    }
    SwitchRow {
        page: root
        icon: "info"
        title: root.tr("Show the real system")
        sub: root.tr("For support, until the next start")
        on: Boolean(root.sys?.showReal)
        onMoved: on => root.sys?.setShowReal(on)
    }

    Heading {
        page: root
        text: root.tr("Related")
    }
    LinkRow {
        page: root
        icon: "device-manager"
        title: root.tr("Device Manager")
        sub: root.tr("Drivers and hardware properties")
        onOpened: root.go(1076, -1)
    }
    LinkRow {
        page: root
        icon: "monitor"
        title: root.tr("Display")
        sub: root.tr("Monitors, brightness")
        onOpened: root.go(1020, -1)
    }
    LinkRow {
        page: root
        icon: "storage"
        title: root.tr("Storage")
        sub: root.tr("Storage space, drives")
        onOpened: root.go(1023, -1)
    }

    component Specs: Expander {
        id: specs

        property var list: []
        readonly property var filled: specs.list.filter(row => row[1])

        page: root
        open: true

        Item {
            width: specs.width
            height: lines.height + 24

            Rectangle {
                width: parent.width
                height: 1
                color: root.kit?.dividerColor ?? "#323232"
            }
            Column {
                id: lines

                x: 58
                y: 12
                width: parent.width - 200
                spacing: 6

                Repeater {
                    model: specs.filled

                    Row {
                        id: line

                        required property var modelData

                        Label {
                            page: root
                            width: 170
                            text: line.modelData[0]
                        }
                        Label {
                            page: root
                            width: lines.width - 170
                            text: line.modelData[1]
                            soft: true
                        }
                    }
                }
            }
            PushButton {
                page: root
                x: parent.width - width - 16
                y: 14
                text: root.tr("Copy")
                onClicked: root.sys.copy(specs.filled.map(row => row.join("\t")).join("\n"))
            }
        }
    }
}
