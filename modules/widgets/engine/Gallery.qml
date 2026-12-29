// SPDX-License-Identifier: GPL-3.0-or-later
// Every widget there is, tried out before it is added
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rectangle {
    id: root

    required property var engine
    property string screen: ""
    readonly property var look: root.engine.look
    property string chosen: root.engine.catalog[0]?.id ?? ""
    property string size: root.info?.sizes.includes("medium") ? "medium" : root.info?.sizes[0] ?? "medium"
    readonly property var info: root.engine.info(root.chosen)
    // Beside each other when there is room for both, else the list alone and then the widget
    readonly property bool wide: root.width >= 560
    property bool looking: false

    signal done()
    // Where it goes instead of on the board
    property var put: null

    color: root.look.board

    MouseArea {
        anchors.fill: parent
        onWheel: event => event.accepted = true
    }

    Item {
        id: head

        width: parent.width
        height: 40

        Btn {
            id: back

            anchors.verticalCenter: parent.verticalCenter
            icon: !root.wide && root.looking ? "arrow_back" : "close"
            onClicked: !root.wide && root.looking ? root.looking = false : root.done()
        }

        Txt {
            x: 40
            anchors.verticalCenter: parent.verticalCenter
            title: true
            text: root.engine.tr("Add widgets")
        }
    }

    Rows {
        id: list

        y: 48
        width: root.wide ? root.width - root.look.cardWidth - 32 : root.width
        height: parent.height - y
        visible: root.wide || !root.looking
        spacing: 2
        model: [...root.engine.catalog.filter(w => !w.free), ...(root.put ? root.engine.catalog.filter(w => w.free) : [])]

        delegate: Tile {
            id: line

            required property var modelData
            readonly property bool on: line.modelData.id === root.chosen

            width: ListView.view.width - 8
            height: 44
            button: true
            plain: !line.on
            onClicked: {
                root.chosen = line.modelData.id;
                root.looking = true;
            }

            Rectangle {
                visible: line.on && root.look.windows
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 16
                radius: 1.5
                color: root.look.accent
            }

            Image {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: root.look.windows
                width: 20
                height: 20
                source: root.look.windows && line.modelData.icon ? "file://" + line.modelData.icon : ""
                sourceSize: Qt.size(40, 40)
                mipmap: true
            }

            Glyph {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.look.windows
                name: line.modelData.symbol
                size: 20
                color: line.on ? root.look.accent : root.look.fg
            }

            Column {
                x: 44
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 8

                Txt {
                    width: parent.width
                    strong: line.on
                    text: root.engine.tr(line.modelData.name)
                }

                Txt {
                    width: parent.width
                    sub: true
                    font.pixelSize: 11
                    text: root.engine.tr(line.modelData.description)
                }
            }
        }
    }

    Item {
        x: root.width - width
        y: 48
        width: root.wide ? root.look.cardWidth : root.width
        height: parent.height - y
        visible: root.wide || root.looking

        Row {
            id: sizes

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 4

            Repeater {
                model: root.info?.sizes ?? []

                delegate: Btn {
                    required property string modelData

                    text: ({ small: root.engine.tr("Small"), medium: root.engine.tr("Medium"), large: root.engine.tr("Large") })[modelData]
                    on: root.size === modelData
                    onClicked: root.size = modelData
                }
            }
        }

        // A new one for each choice, so that nothing of the last one stays
        Repeater {
            model: root.info ? [`${root.chosen} ${root.size}`] : []

            delegate: Card {
                id: sample
                required property string modelData

                anchors.horizontalCenter: parent.horizontalCenter
                y: 40
                transformOrigin: Item.Top
                zoom: Math.min(1, root.look.cardWidth / full.width)

                // White letters on a light board would not be seen
                Rectangle {
                    z: -1
                    visible: sample.free
                    anchors.fill: parent
                    anchors.margins: -8 / sample.zoom
                    radius: 8 / sample.zoom
                    color: "#3b4252"
                }
                engine: root.engine
                key: "trial"
                screen: root.screen
                trial: ({ id: modelData.split(" ")[0], size: modelData.split(" ")[1] })
                live: true
            }
        }

        Btn {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40 + (root.info?.free ? root.info.height * Math.min(1, root.look.cardWidth / root.info.width) + 12 : root.look.heightOf(root.size)) + 16
            width: root.look.cardWidth
            implicitHeight: 32
            main: true
            text: root.engine.tr("Pin")
            icon: "push_pin"
            onClicked: {
                if (root.put)
                    root.put(root.chosen, root.size);
                else
                    root.engine.add(root.chosen, root.size, null);
                root.done();
            }
        }
    }
}
