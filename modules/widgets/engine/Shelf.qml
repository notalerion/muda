// SPDX-License-Identifier: GPL-3.0-or-later
// All widgets for the desktop as they will look, alive. A click puts one there
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    required property var engine
    property string screen: ""
    required property var put // (id, size)
    readonly property var look: root.engine.look
    property string kind: "free"

    signal done()

    Row {
        id: head

        spacing: 6

        Btn {
            icon: "close"
            hint: root.engine.tr("Close")
            onClicked: root.done()
        }
        Txt {
            height: 28
            rightPadding: 12
            verticalAlignment: Text.AlignVCenter
            title: true
            text: root.engine.tr("Add widgets")
        }
        Repeater {
            model: [["free", "Themes"], ["card", "Cards"]]

            delegate: Btn {
                required property var modelData

                text: root.engine.tr(modelData[1])
                on: root.kind === modelData[0]
                onClicked: root.kind = modelData[0]
            }
        }
    }

    GridView {
        id: grid

        readonly property int columns: Math.max(1, Math.floor(width / 230))

        y: 44
        width: root.width
        height: root.height - y
        clip: true
        cellWidth: Math.floor(width / columns)
        cellHeight: root.kind === "free" ? 184 : 226
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 0
        model: root.engine.catalog.filter(w => Boolean(w.free) === (root.kind === "free"))

        delegate: Item {
            id: cell

            required property var modelData

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 5
                radius: root.look.tileRadius
                color: root.look.tile
                border.width: hand.containsMouse ? 2 : 1
                border.color: hand.containsMouse ? root.look.accent : root.look.line

                Rectangle {
                    id: stage

                    x: 6
                    y: 6
                    width: parent.width - 12
                    height: parent.height - 40
                    radius: Math.max(0, parent.radius - 2)
                    clip: true
                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: "#3f5f8f"
                        }
                        GradientStop {
                            position: 1
                            color: "#22304a"
                        }
                    }

                    Card {
                        readonly property size whole: root.engine.measure(cell.modelData.id, cell.modelData.sizes[0])

                        engine: root.engine
                        key: "shelf"
                        screen: root.screen
                        trial: ({ id: cell.modelData.id, size: cell.modelData.sizes[0] })
                        live: true
                        onDesktop: true
                        dress: "card"
                        zoom: Math.min(1, (stage.width - 12) / whole.width, (stage.height - 12) / whole.height)
                        x: (stage.width - shownWidth) / 2
                        y: (stage.height - shownHeight) / 2
                    }
                }
                Txt {
                    x: 10
                    y: parent.height - 28
                    width: parent.width - 20
                    strong: true
                    text: root.engine.tr(cell.modelData.name)
                }
                MouseArea {
                    id: hand

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: root.engine.tr(cell.modelData.name) + ". " + root.engine.tr(cell.modelData.description)
                    onClicked: root.put(cell.modelData.id, cell.modelData.sizes[0])
                }
            }
        }
    }
}
