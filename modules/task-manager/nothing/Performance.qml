// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var devices: monitor?.devices ?? []
    readonly property var current: monitor?.current ?? null

    ListView {
        id: side

        width: Math.min(264, root.width * 0.34)
        height: parent.height
        clip: true
        spacing: 8
        boundsBehavior: Flickable.StopAtBounds
        model: root.devices.length

        delegate: Rectangle {
            id: entry

            required property int index
            readonly property var device: root.devices[index] ?? ({ title: "", value: 0, lines: [], id: "" })
            readonly property bool current: root.current?.id === device.id
            readonly property color ink: current ? root.ui.base : root.ui.text

            width: side.width
            height: 64
            radius: 32
            color: current ? root.ui.text : entryMouse.containsMouse ? root.ui.hover : root.ui.card

            Words {
                x: 24
                y: 13
                width: parent.width - x - value.width - 24
                ui: root.ui
                color: entry.ink
                text: entry.device.title
            }

            Words {
                x: 24
                y: 34
                width: parent.width - x - value.width - 24
                ui: root.ui
                size: 11
                mono: true
                color: entry.current ? entry.ink : root.ui.dim
                text: entry.device.lines[0] ?? ""
            }

            Digits {
                id: value

                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 24
                color: entry.device.value >= 90 && entry.device.kind !== "net" ? root.ui.red : entry.ink
                visible: entry.device.kind !== "net"
                width: visible ? implicitWidth : 0
                text: root.monitor.percent(entry.device.value)
            }

            MouseArea {
                id: entryMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.monitor.device = entry.device.id
            }
        }
    }

    Item {
        id: detail

        anchors.left: side.right
        anchors.leftMargin: 28
        anchors.right: parent.right
        height: parent.height

        Words {
            width: parent.width
            ui: root.ui
            size: 12
            mono: true
            color: root.ui?.dim ?? "white"
            text: root.current?.about ?? ""
        }

        Digits {
            id: large

            y: 26
            ui: root.ui
            size: 84
            color: root.current?.value >= 90 && root.current?.kind !== "net" ? root.ui.red : root.ui?.text ?? "white"
            text: root.current?.kind === "net" ? root.current.big[2]?.[1] ?? "" : root.monitor?.percent(root.current?.value ?? 0) ?? ""
        }

        Words {
            id: note

            y: large.y + large.height + 8
            width: parent.width
            visible: text !== ""
            ui: root.ui
            color: root.ui?.red ?? "white"
            wrapMode: Text.Wrap
            text: root.current?.note ?? ""
        }

        Column {
            id: graphs

            readonly property int count: root.current?.graphs.length ?? 0

            y: note.visible ? note.y + note.height + 14 : large.y + large.height + 14
            width: parent.width
            height: parent.height - y - figures.height - 16
            spacing: 10

            Repeater {
                model: graphs.count

                Item {
                    id: block

                    required property int index
                    readonly property var graph: root.current?.graphs[index] ?? null

                    width: graphs.width
                    height: (graphs.height - 10 * (graphs.count - 1)) / graphs.count

                    Words {
                        ui: root.ui
                        size: 11
                        mono: true
                        color: root.ui.dim
                        text: block.graph?.label ?? ""
                    }

                    Words {
                        anchors.right: parent.right
                        ui: root.ui
                        size: 11
                        mono: true
                        color: root.ui.dim
                        text: block.graph?.top ?? ""
                    }

                    Dots {
                        y: 22
                        width: parent.width
                        height: parent.height - y
                        ui: root.ui
                        graph: block.graph
                    }
                }
            }
        }

        Flow {
            id: figures

            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 8

            Repeater {
                model: [...(root.current?.big ?? []).filter(b => b !== null), ...(root.current?.small ?? [])].length

                Column {
                    id: figure

                    required property int index
                    readonly property var item: [...(root.current?.big ?? []).filter(b => b !== null), ...(root.current?.small ?? [])][index] ?? ["", ""]

                    width: Math.floor((figures.width - 24) / 4)

                    Words {
                        width: parent.width
                        ui: root.ui
                        size: 11
                        mono: true
                        color: root.ui.dim
                        text: String(figure.item[0]).replace(/:$/, "")
                    }

                    Words {
                        width: parent.width
                        ui: root.ui
                        size: 14
                        text: figure.item[1]
                    }
                }
            }
        }
    }
}
