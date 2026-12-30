// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml (pill, chips, discs), filled from services.emoji
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

KeyPanel {
    id: root

    readonly property var source: root.services.emoji
    readonly property var tabs: ["emoji", "kaomoji", "symbols"]

    slot: "emoji"
    keyboard: !root.source.busy
    onOpenChanged: root.open ? root.source.load() : root.source.forget()

    card: Item {
        id: panel

        property int tab: 0
        readonly property bool faces: root.tabs[panel.tab] === "kaomoji" && search.text === ""
        readonly property int columns: panel.faces ? 3 : 10
        readonly property var lines: root.source.lines(root.tabs[panel.tab], search.text, panel.columns)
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

        function show(tab: int): void {
            search.text = "";
            panel.tab = tab;
            search.input.forceActiveFocus();
        }

        width: Math.min(728, root.width - 32)
        height: Math.min(640, root.height - 160)
        focus: true
        onLinesChanged: Qt.callLater(panel.start)
        Component.onCompleted: search.input.forceActiveFocus()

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
            chips: root.tabs.map(t => root.tr(t))
            at: panel.tab
            onPicked: i => panel.show(i)

            input.Keys.onPressed: event => {
                const key = event.key;
                if (key === Qt.Key_Escape)
                    root.dismiss();
                else if (key === Qt.Key_Up || key === Qt.Key_Down)
                    panel.go(0, key === Qt.Key_Up ? -1 : 1);
                else if (key === Qt.Key_Left || key === Qt.Key_Right)
                    panel.go(key === Qt.Key_Left ? -1 : 1, 0);
                else if (key === Qt.Key_Tab || key === Qt.Key_Backtab)
                    panel.show((panel.tab + (key === Qt.Key_Tab ? 1 : 2)) % 3);
                else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && panel.chosen) {
                    root.source.write(panel.chosen);
                    root.dismiss();
                } else
                    return;
                event.accepted = true;
            }
        }

        Lb {
            anchors.centerIn: list
            visible: search.text !== "" && panel.lines.length === 0
            text: root.tr("no matches")
        }

        ListView {
            id: list

            anchors { fill: parent; topMargin: 116; leftMargin: 34; rightMargin: 34; bottomMargin: 72 }
            clip: true
            model: panel.lines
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
                        readonly property bool on: panel.place.line === line.index && panel.place.at === cell.index

                        x: cell.index * width
                        width: line.width / panel.columns
                        height: 66

                        Rectangle {
                            anchors.centerIn: parent
                            width: panel.faces ? parent.width - 8 : height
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
                                font.pixelSize: panel.faces ? 15 : 27
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: panel.place = { line: line.index, at: cell.index }
                            onClicked: root.source.write(cell.modelData)
                        }
                    }
                }
            }
        }

        Lb {
            anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 42; bottom: parent.bottom; bottomMargin: 30 }
            elide: Text.ElideRight
            text: panel.chosen?.[1] ?? ""
            color: Theme.fg
        }

        Row {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 28 }
            spacing: 34

            Repeater {
                model: [`←↑↓→ ${root.tr("select")}`, `↵ ${root.tr("write")}`, `tab ${root.tr("filter")}`, `esc ${root.tr("close")}`]

                Lb {
                    required property string modelData

                    text: modelData
                }
            }
        }
    }
}
