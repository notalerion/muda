// SPDX-License-Identifier: GPL-3.0-or-later
// Emoji, symbols and kaomoji. Typing searches, the arrows choose, Enter writes and closes, a click writes and stays.
// For the default style; that of nothing is Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"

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

        width: 460
        height: Math.min(480, root.height - 80)
        focus: true

        KeySearch {
            id: search

            x: 20
            y: 20
            width: parent.width - 40
            tokens: root.tokens
            theme: root.theme
            hint: root.tr("Search emoji and symbols")
            input.Keys.onPressed: event => choice.press(event)
        }

        Row {
            id: tabs

            x: 20
            y: 70
            spacing: 6

            Repeater {
                model: choice.tabs

                Rectangle {
                    id: tab

                    required property var modelData
                    readonly property bool lit: choice.tab === tab.modelData.id

                    width: tabText.implicitWidth + 28
                    height: 30
                    radius: 15
                    color: tab.lit ? (root.tokens?.plain ? root.theme.accent : root.theme.fg) : tabArea.containsMouse ? root.theme.s3 : root.theme.s2

                    KeyText {
                        id: tabText

                        anchors.centerIn: parent
                        tokens: root.tokens
                        text: root.tr(tab.modelData.text)
                        color: tab.lit ? root.theme.bg : root.theme.grey
                        px: 11
                    }

                    MouseArea {
                        id: tabArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: choice.show(tab.modelData.id)
                    }
                }
            }
        }

        KeyText {
            anchors.centerIn: list
            visible: choice.unmatched
            tokens: root.tokens
            text: root.tr("Nothing found")
            color: root.theme.grey
        }

        ListView {
            id: list

            anchors {
                fill: parent
                topMargin: 110
                leftMargin: 20
                rightMargin: 20
                bottomMargin: 44
            }
            clip: true
            model: choice.lines
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: line

                required property var modelData
                required property int index

                width: ListView.view.width
                height: line.modelData.title ? 32 : 42

                KeyText {
                    visible: line.modelData.title !== ""
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    tokens: root.tokens
                    text: root.tr(line.modelData.title)
                    color: root.theme.grey
                    px: 10
                }

                Repeater {
                    model: line.modelData.items

                    Rectangle {
                        id: cell

                        required property var modelData
                        required property int index
                        readonly property bool current: choice.isAt(line.index, cell.index)

                        x: cell.index * width
                        width: line.width / choice.columns
                        height: 42
                        radius: 14
                        color: cell.current ? root.theme.s3 : "transparent"

                        Text {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 8)
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 7
                            text: cell.modelData[0]
                            textFormat: Text.PlainText
                            color: root.theme.fg
                            font.pixelSize: choice.faces ? 13 : 23
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: choice.place = { line: line.index, at: cell.index }
                            onClicked: root.source.write(cell.modelData)
                        }
                    }
                }
            }
        }

        KeyText {
            x: 24
            y: parent.height - 31
            width: parent.width - 48
            elide: Text.ElideRight
            tokens: root.tokens
            text: choice.chosen?.[1] ?? ""
            color: root.theme.grey
            px: 10
        }
    }
}
