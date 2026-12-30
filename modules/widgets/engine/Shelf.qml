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

    // One preview after the other, each in a picture of its own: the first time a shader is drawn it is compiled, and all
    // of them in one picture let the whole shell stand
    property var waiting: []

    FrameAnimation {
        running: root.waiting.length > 0
        onTriggered: {
            if (currentFrame % 2)
                return;
            root.waiting[0].turn = true;
            root.waiting = root.waiting.slice(1);
        }
    }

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
            property bool turn: false

            Component.onCompleted: {
                if (!cell.modelData.preview)
                    root.waiting = [...root.waiting, cell];
            }
            Component.onDestruction: root.waiting = root.waiting.filter(c => c !== cell)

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

                    // Those whose shaders take a second and more without a good graphics card (README.md)
                    Image {
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        mipmap: true
                        source: cell.modelData.preview ? "file://" + cell.modelData.preview : ""
                    }
                    Loader {
                        anchors.fill: parent
                        active: cell.turn && !cell.modelData.preview
                        sourceComponent: Item {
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
