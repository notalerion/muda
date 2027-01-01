// SPDX-License-Identifier: GPL-3.0-or-later
// From: examples/style-minimal, its launcher. For a style that brings none of its own
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/default"

PanelSurface {
    id: root

    readonly property var look: Object.assign({ bg: "#181926", surface: "#24273a", fg: "#cad3f5", muted: "#6e738d", border: "#363a4f", width: 420, height: 320, radius: 14, offset: 56 }, root.tokens)

    function start(row: var): void {
        if (!row)
            return;
        row.run();
        root.dismiss();
    }

    slot: "launcher"
    style: "default"
    overBar: true
    fresh: true

    view: PanelView {
        id: picture

        firstFocus: field
        motion: way

        AtOnce {
            id: way
        }

        Hits {
            id: hits

            services: root.services
            typed: field.text
            shown: root.wanted
        }

        RowChoice {
            id: choice

            rows: hits.words !== "" ? hits.rows : root.services.apps.search("").map(e => ({ key: `apps:${e.id}`, group: "apps", id: e.id, name: e.name, run: () => root.services.apps.launch(e.id) }))
            onAtChanged: list.positionViewAtIndex(choice.at, ListView.Contain)
        }

        CardFrame {
            x: Math.min(root.look.offset, Math.max(12, picture.width - width - 12))
            y: Math.max(16, Math.floor((picture.height - height) / 2))
            width: Math.max(200, Math.min(root.look.width, picture.width - 32))
            height: Math.max(180, Math.min(root.look.height, picture.height - 64))
            bgColor: root.look.bg
            borderColor: root.look.border
            cornerRadius: root.look.radius

            MouseArea {
                anchors.fill: parent
            }

            TextInput {
                id: field

                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 20 }
                color: root.look.fg
                font.pixelSize: 15
                clip: true
                onTextChanged: choice.best()
                Keys.onUpPressed: choice.step(-1)
                Keys.onDownPressed: choice.step(1)
                Keys.onReturnPressed: root.start(choice.current)
                Keys.onEnterPressed: root.start(choice.current)

                Text {
                    visible: field.text === ""
                    text: root.tr("Search")
                    color: root.look.muted
                    font: field.font
                }
            }

            ListView {
                id: list

                anchors { top: field.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
                clip: true
                model: KeyedRows {
                    objectProp: "key"
                    rows: choice.rows
                }

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index

                    width: list.width
                    height: 36
                    radius: 8
                    color: choice.at === row.index ? root.look.surface : "transparent"

                    Text {
                        anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                        text: row.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: root.look.fg
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.start(row.modelData)
                    }
                }
            }
        }
    }
}
