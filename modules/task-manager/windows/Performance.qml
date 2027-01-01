// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../kit" as Kit

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var devices: monitor?.devices ?? []
    readonly property var current: monitor?.current ?? null
    readonly property bool narrow: root.width < 640

    ListView {
        id: side

        y: 8
        x: 4
        width: root.narrow ? 76 : 216
        height: parent.height - 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.devices.length
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }

        delegate: Rectangle {
            id: entry

            required property int index
            readonly property var device: root.devices[index] ?? ({ lines: [], graphs: [], title: "", kind: "cpu", id: "" })
            readonly property bool tall: device.lines.length > 1
            readonly property bool current: root.current?.id === device.id

            width: side.width - 12
            height: tall ? 70 : 60
            radius: 4
            color: current ? root.ui.shades.device : entryMouse.containsMouse ? root.ui.hover : "transparent"

            Graph {
                x: 8
                y: 10
                width: 60
                height: entry.height - 20
                ui: root.ui
                grid: false
                kind: entry.device.kind
                graph: entry.device.graphs.length > 1 && entry.device.kind === "net" ? entry.device.graphs[1] : entry.device.graphs[0] ?? null
            }

            Column {
                visible: !root.narrow
                x: 78
                y: 7
                width: parent.width - x - 4

                Words {
                    ui: root.ui
                    width: parent.width
                    size: 15
                    text: entry.device.title
                }

                Repeater {
                    model: entry.device.lines.length

                    Words {
                        required property int index

                        ui: root.ui
                        width: parent.width
                        color: root.ui.dark ? root.ui.shades.deviceText : root.ui.dim
                        text: entry.device.lines[index] ?? ""
                    }
                }
            }

            MouseArea {
                id: entryMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.monitor.device = entry.device.id
            }
        }
    }

    Flickable {
        id: detail

        anchors.left: side.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 24
        height: parent.height
        contentHeight: Math.max(height, body.y + graphs.y + 190 + numbers.height + 24)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
            parent: detail
            anchors.right: detail.right
            anchors.rightMargin: -16
            height: detail.height
        }

        Item {
            id: body

            y: 14
            width: parent.width
            height: detail.contentHeight - y

            Words {
                id: title

                ui: root.ui
                size: 28
                text: root.current?.title ?? ""
            }

            Words {
                anchors.right: parent.right
                anchors.left: title.right
                anchors.leftMargin: 24
                anchors.baseline: title.baseline
                horizontalAlignment: Text.AlignRight
                ui: root.ui
                size: 16
                text: root.current?.about ?? ""
            }

            Words {
                id: note

                y: 44
                width: parent.width
                visible: text !== ""
                ui: root.ui
                color: root.ui?.warn ?? "white"
                wrapMode: Text.Wrap
                text: root.current?.note ?? ""
            }

            // The first graph takes what is left over; a second one stays low
            Column {
                id: graphs

                readonly property int count: root.current?.graphs.length ?? 0
                readonly property int free: body.height - y - numbers.height - 24 - (parts.visible ? 88 : 0)

                y: note.visible ? note.y + note.height + 10 : 46
                width: parent.width

                Repeater {
                    model: graphs.count

                    Item {
                        id: block

                        required property int index
                        readonly property var graph: root.current?.graphs[index] ?? null

                        width: graphs.width
                        height: graph?.low ? 104 : Math.max(100, graphs.free - (graphs.count - 1) * 104)

                        Words {
                            ui: root.ui
                            color: root.ui.dim
                            text: block.graph?.label ?? ""
                        }

                        Words {
                            anchors.right: parent.right
                            ui: root.ui
                            color: root.ui.dim
                            text: block.graph?.top ?? ""
                        }

                        Graph {
                            y: 18
                            width: parent.width
                            height: parent.height - 38
                            ui: root.ui
                            kind: root.current?.kind ?? "cpu"
                            graph: block.graph
                        }

                        Words {
                            anchors.bottom: parent.bottom
                            ui: root.ui
                            color: root.ui.dim
                            text: block.graph?.bottom ?? ""
                        }

                        Words {
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            ui: root.ui
                            color: root.ui.dim
                            text: "0"
                        }
                    }
                }

                Item {
                    id: parts

                    visible: root.current?.parts !== undefined
                    width: parent.width
                    height: 88

                    Words {
                        y: 8
                        ui: root.ui
                        color: root.ui.dim
                        text: root.monitor?.tr("Memory composition") ?? ""
                    }

                    Rectangle {
                        id: strip

                        y: 28
                        width: parent.width
                        height: 48
                        color: "transparent"
                        border.color: root.ui?.kinds.memory[0] ?? "white"

                        Row {
                            anchors.fill: parent
                            anchors.margins: 1

                            Repeater {
                                model: 4

                                Item {
                                    required property int index

                                    width: (root.current?.parts?.[index] ?? 0) * (strip.width - 2)
                                    height: strip.height - 2

                                    Rectangle {
                                        anchors.fill: parent
                                        color: root.ui.kinds.memory[1]
                                        opacity: [1, 0.7, 0.35, 0][parent.index]
                                    }

                                    Rectangle {
                                        visible: parent.index < 3
                                        anchors.right: parent.right
                                        width: 1
                                        height: parent.height
                                        color: root.ui.kinds.memory[0]
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: numbers

                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                width: parent.width
                height: Math.max(big.height, small.height)

                // null in the list starts a new line
                Column {
                    id: big

                    readonly property var lines: {
                        const out = [[]];
                        for (const item of root.current?.big ?? []) {
                            if (item === null || out[out.length - 1].length === 3)
                                out.push([]);
                            if (item)
                                out[out.length - 1].push(item);
                        }
                        return out;
                    }

                    spacing: 10

                    Repeater {
                        model: big.lines.length

                        Row {
                            id: bigLine

                            required property int index
                            readonly property var items: big.lines[index] ?? []

                            spacing: 20

                            Repeater {
                                model: bigLine.items.length

                                Column {
                                    id: figure

                                    required property int index
                                    readonly property var item: bigLine.items[index] ?? ["", ""]

                                    width: Math.max(54, implicitWidth)

                                    Words {
                                        ui: root.ui
                                        color: root.ui.dim
                                        text: figure.item[0]
                                    }

                                    Words {
                                        ui: root.ui
                                        size: 20
                                        text: figure.item[1]
                                    }
                                }
                            }
                        }
                    }
                }

                Grid {
                    id: small

                    x: Math.max(big.width + 24, 226)
                    columns: 2
                    columnSpacing: 14
                    rowSpacing: 4
                    visible: x + width <= parent.width + 40

                    Repeater {
                        model: 2 * (root.current?.small.length ?? 0)

                        Words {
                            required property int index

                            ui: root.ui
                            color: index % 2 ? root.ui.text : root.ui.dim
                            text: root.current?.small[Math.floor(index / 2)]?.[index % 2] ?? ""
                        }
                    }
                }
            }
        }
    }
}
