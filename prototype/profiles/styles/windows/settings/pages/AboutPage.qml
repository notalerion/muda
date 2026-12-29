// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    DeviceHeader { page: root }

    Specs {
        icon: "info"
        title: root.tr("Device specifications")
        list: [
            [root.tr("Device name"), root.sys?.hostName],
            [root.tr("Model"), root.sys?.device],
            [root.tr("Processor"), root.sys?.processor],
            [root.tr("Installed RAM"), root.sys?.memory],
            [root.tr("Firmware"), root.sys?.firmware]
        ]
    }
    Specs {
        icon: "monitor"
        title: root.tr("System specifications")
        list: [
            [root.tr("Edition"), root.sys?.osName],
            [root.tr("Kernel"), root.sys?.kernel],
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

    Heading {
        page: root
        text: root.tr("Related settings")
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
