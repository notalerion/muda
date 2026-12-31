// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml (pill, chips, discs), filled from services.emoji
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

KeyPanel {
    id: root

    readonly property var source: root.services.emoji

    slot: "emoji"
    keyboard: !root.source.busy

    card: Item {
        id: panel

        EmojiChoice {
            id: choice

            source: root.source
            field: search.input
            list: list
            onDone: root.dismiss()
        }

        width: Math.min(728, root.width - 32)
        height: Math.min(640, root.height - 160)
        focus: true

        Skin {
            tokens: root.tokens
            services: root.services
        }

        SearchPill {
            id: search

            x: 34
            y: 30
            width: parent.width - 68
            hint: root.tr("Search emoji")
            chips: choice.tabs.map(tab => root.tr(tab.id))
            at: choice.tabAt
            onPicked: i => choice.show(choice.tabs[i].id)

            input.Keys.onPressed: event => choice.press(event)
        }

        Lb {
            anchors.centerIn: list
            visible: choice.unmatched
            text: root.tr("no matches")
        }

        ListView {
            id: list

            anchors { fill: parent; topMargin: 116; leftMargin: 34; rightMargin: 34; bottomMargin: 72 }
            clip: true
            model: choice.lines
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: line

                required property var modelData
                required property int index

                width: ListView.view.width
                height: line.modelData.title ? 44 : 66

                Lb {
                    visible: Boolean(line.modelData.title)
                    anchors { left: parent.left; leftMargin: 8; bottom: parent.bottom; bottomMargin: 10 }
                    text: root.tr(line.modelData.title)
                }

                Repeater {
                    model: line.modelData.items

                    Item {
                        id: cell

                        required property var modelData
                        required property int index
                        readonly property bool on: choice.isAt(line.index, cell.index)

                        x: cell.index * width
                        width: line.width / choice.columns
                        height: 66

                        Rectangle {
                            anchors.centerIn: parent
                            width: choice.faces ? parent.width - 8 : height
                            height: Math.min(58, line.width / 10 - 4)
                            radius: height / 2
                            color: cell.on ? Theme.fg : Theme.tile("panels")

                            Text {
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 16)
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 8
                                text: cell.modelData[0]
                                textFormat: Text.PlainText
                                color: cell.on ? Theme.ink : Theme.fg
                                font.pixelSize: choice.faces ? 15 : 27
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: choice.place = { line: line.index, at: cell.index }
                            onClicked: root.source.write(cell.modelData)
                        }
                    }
                }
            }
        }

        Lb {
            anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 42; bottom: parent.bottom; bottomMargin: 30 }
            elide: Text.ElideRight
            text: choice.chosen?.[1] ?? ""
            color: Theme.fg
        }

        KeyHints {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 28 }
            plated: (root.screen?.height ?? 0) > (root.screen?.width ?? 0)
            words: [`←↑↓→ ${root.tr("select")}`, `↵ ${root.tr("write")}`, `tab ${root.tr("filter")}`, `esc ${root.tr("close")}`]
        }
    }
}
