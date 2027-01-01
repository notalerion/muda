// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Performance.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "parts"

Item {
    id: root

    property var ui: null
    readonly property var look: ui?.look ?? null
    readonly property var monitor: ui?.monitor ?? null
    readonly property var devices: monitor?.devices ?? []
    readonly property var current: monitor?.current ?? null
    readonly property var symbols: ({ cpu: "memory", memory: "memory_alt", disk: "hard_drive", net: "lan", gpu: "developer_board" })

    function move(by: int): void {
        const at = root.devices.findIndex(d => d.id === root.current?.id);
        const next = root.devices[Math.max(0, Math.min(root.devices.length - 1, at + by))];
        if (next)
            root.monitor.device = next.id;
    }

    ListView {
        id: side

        x: 16
        y: 16
        width: Math.min(248, root.width * 0.36)
        height: parent.height - 32
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: root.devices.length

        delegate: Rectangle {
            id: entry

            required property int index
            readonly property var device: root.devices[index] ?? ({ title: "", value: 0, lines: [], id: "", kind: "" })
            readonly property bool chosen: root.current?.id === device.id
            readonly property color ink: chosen ? root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : root.look.text

            width: side.width
            height: 64
            topLeftRadius: chosen ? 32 : index === 0 ? 24 : 4
            topRightRadius: topLeftRadius
            bottomLeftRadius: chosen ? 32 : index === side.count - 1 ? 24 : 4
            bottomRightRadius: bottomLeftRadius
            color: Qt.tint(chosen ? root.look.tone("secondaryContainer", "#384956", "#d3e5f5") : root.look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(ink, entryMouse.containsMouse ? 0.08 : 0))

            Rectangle {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                radius: 20
                color: entry.chosen ? root.look.accentColor : root.look.control

                Symbol {
                    anchors.centerIn: parent
                    fill: entry.chosen ? 1 : 0
                    color: entry.chosen ? root.look.accentInk : root.look.text
                    text: root.symbols[entry.device.kind] ?? ""
                }
            }

            Column {
                x: 64
                width: parent.width - x - 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Words {
                    width: parent.width
                    look: root.look
                    strong: true
                    color: entry.ink
                    text: entry.device.title
                }

                Words {
                    width: parent.width
                    look: root.look
                    font.pixelSize: 12
                    color: entry.chosen ? entry.ink : root.look.dim
                    text: entry.device.lines[entry.device.lines.length - 1] ?? ""
                }
            }

            MouseArea {
                id: entryMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.monitor.device = entry.device.id
            }
        }
    }

    Item {
        id: detail

        readonly property var figures: [...(root.current?.big ?? []).filter(b => b !== null), ...(root.current?.small ?? [])]

        x: side.x + side.width + 20
        y: 16
        width: parent.width - x - 20
        height: parent.height - 32
        visible: root.current !== null

        Words {
            id: name

            width: parent.width
            look: root.look
            font.pixelSize: 22
            text: root.current?.title ?? ""
        }

        Words {
            id: about

            y: name.height + 2
            width: parent.width
            look: root.look
            color: root.look?.dim ?? "white"
            text: root.current?.about ?? ""
        }

        Words {
            id: note

            y: about.y + about.height + 8
            width: parent.width
            visible: text !== ""
            look: root.look
            color: root.look?.bad ?? "white"
            wrapMode: Text.Wrap
            text: root.current?.note ?? ""
        }

        Column {
            id: graphs

            readonly property int count: root.current?.graphs.length ?? 0

            y: (note.visible ? note.y + note.height : about.y + about.height) + 12
            width: parent.width
            height: parent.height - y - figures.height - 12
            spacing: 8

            Repeater {
                model: graphs.count

                Rectangle {
                    id: block

                    required property int index
                    readonly property var graph: root.current?.graphs[index] ?? null

                    width: graphs.width
                    height: (graphs.height - 8 * (graphs.count - 1)) / Math.max(1, graphs.count)
                    radius: 24
                    color: root.look.tone("surfaceContainer", "#1c2024", "#ecedf6")

                    Words {
                        x: 16
                        y: 12
                        look: root.look
                        font.pixelSize: 13
                        color: root.look.dim
                        text: block.graph?.label ?? ""
                    }

                    Words {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        y: 12
                        look: root.look
                        font.pixelSize: 13
                        color: root.look.dim
                        text: block.graph?.top ?? ""
                    }

                    Item {
                        id: field

                        x: 16
                        y: 40
                        width: parent.width - 32
                        height: Math.max(0, parent.height - y - 16)

                        // A line of 61 seconds, the newest at the right
                        function points(values: var, closed: bool): var {
                            const max = block.graph?.max || 1;
                            const line = values.map((v, i) => Qt.point(width * (61 - values.length + i) / 60, height * (1 - Math.max(0, Math.min(1, v / max)))));
                            if (!closed || line.length === 0)
                                return line;
                            return [Qt.point(line[0].x, height), ...line, Qt.point(line[line.length - 1].x, height)];
                        }

                        Repeater {
                            model: block.graph?.lines.length ?? 0

                            Shape {
                                id: curve

                                required property int index
                                readonly property var line: block.graph?.lines[index] ?? ({ values: [] })
                                readonly property color ink: line.dashed ? root.look.tone("tertiary", "#cdc0e9", "#645a7d") : root.look.accentColor

                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer

                                ShapePath {
                                    strokeWidth: -1
                                    fillColor: Qt.alpha(curve.ink, curve.line.dashed ? 0 : 0.18)

                                    PathPolyline {
                                        path: field.points(curve.line.values, true)
                                    }
                                }

                                ShapePath {
                                    strokeWidth: 2
                                    strokeColor: curve.ink
                                    fillColor: "transparent"
                                    joinStyle: ShapePath.RoundJoin
                                    capStyle: ShapePath.RoundCap

                                    PathPolyline {
                                        path: field.points(curve.line.values, false)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Flow {
            id: figures

            readonly property int across: width > 560 ? 4 : 3

            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 8

            Repeater {
                model: detail.figures.length

                Column {
                    id: figure

                    required property int index
                    readonly property var item: detail.figures[index] ?? ["", ""]

                    width: Math.floor((figures.width - 8 * (figures.across - 1)) / figures.across)

                    Words {
                        width: parent.width
                        look: root.look
                        font.pixelSize: 12
                        color: root.look.dim
                        text: String(figure.item[0]).replace(/:$/, "")
                    }

                    Words {
                        width: parent.width
                        look: root.look
                        strong: true
                        text: figure.item[1]
                    }
                }
            }
        }
    }

    Words {
        anchors.centerIn: parent
        visible: root.current === null
        look: root.look
        color: root.look?.dim ?? "white"
        text: root.monitor?.tr("One moment...") ?? ""
    }
}
