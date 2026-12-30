// SPDX-License-Identifier: GPL-3.0-or-later
// Emoji, symbols and kaomoji. Typing searches, the arrows choose, Enter writes and closes, a click writes and stays.
// For the default style; that of nothing is Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var source: root.services.emoji

    slot: "emoji"
    keyboard: !root.source.busy
    onOpenChanged: root.open ? root.source.load() : root.source.forget()

    card: Item {
        id: panel

        property string tab: "emoji"
        readonly property int columns: panel.tab === "kaomoji" && search.text === "" ? 3 : 10
        readonly property var lines: root.source.lines(panel.tab, search.text, panel.columns)
        property var place: ({ line: 0, at: 0 })
        readonly property var chosen: panel.lines[panel.place.line]?.items[panel.place.at] ?? null

        function start(): void {
            panel.place = root.source.moved(panel.lines, { line: -1, at: 0 }, 0, 1);
            if (panel.place.line < 0)
                panel.place = { line: 0, at: 0 };
            list.positionViewAtBeginning();
        }

        function go(dx: int, dy: int): void {
            panel.place = root.source.moved(panel.lines, panel.place, dx, dy);
            list.positionViewAtIndex(panel.place.line, ListView.Contain);
        }

        width: 460
        height: Math.min(480, root.height - 80)
        focus: true
        onLinesChanged: Qt.callLater(panel.start)
        Component.onCompleted: search.input.forceActiveFocus()

        Keys.onPressed: event => {
            event.accepted = true;
            if (event.key === Qt.Key_Escape)
                root.dismiss();
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
                panel.go(0, event.key === Qt.Key_Up ? -1 : 1);
            else if (event.key === Qt.Key_Tab)
                panel.tab = ({ emoji: "kaomoji", kaomoji: "symbols" })[panel.tab] ?? "emoji";
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && panel.chosen) {
                root.source.write(panel.chosen);
                root.dismiss();
            } else
                event.accepted = false;
        }

        KeySearch {
            id: search

            x: 20
            y: 20
            width: parent.width - 40
            tokens: root.tokens
            theme: root.theme
            hint: root.tr("Search emoji and symbols")
            // Left and right belong to the emoji
            input.Keys.onLeftPressed: panel.go(-1, 0)
            input.Keys.onRightPressed: panel.go(1, 0)
        }

        Row {
            id: tabs

            x: 20
            y: 70
            spacing: 6

            Repeater {
                model: [{ id: "emoji", text: "Emoji" }, { id: "kaomoji", text: "Kaomoji" }, { id: "symbols", text: "Symbols" }]

                Rectangle {
                    id: tab

                    required property var modelData
                    readonly property bool lit: panel.tab === tab.modelData.id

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
                        onClicked: {
                            search.text = "";
                            panel.tab = tab.modelData.id;
                        }
                    }
                }
            }
        }

        KeyText {
            anchors.centerIn: list
            visible: search.text !== "" && panel.lines.length === 0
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
            model: panel.lines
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
                        readonly property bool current: panel.place.line === line.index && panel.place.at === cell.index

                        x: cell.index * width
                        width: line.width / panel.columns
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
                            font.pixelSize: panel.columns === 3 ? 13 : 23
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: panel.place = { line: line.index, at: cell.index }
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
            text: panel.chosen?.[1] ?? ""
            color: root.theme.grey
            px: 10
        }
    }
}
