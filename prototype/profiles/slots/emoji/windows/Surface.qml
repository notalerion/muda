// SPDX-License-Identifier: GPL-3.0-or-later
// Win + . , see README.md
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var source: root.services.emoji

    slot: "emoji"
    keyboard: !root.source.busy
    onOpenChanged: root.open ? root.source.load() : root.source.forget()

    card: Rectangle {
        id: panel

        property string tab: "emoji"
        readonly property int columns: panel.tab === "kaomoji" && search.text === "" ? 2 : 8
        readonly property var lines: root.source.lines(panel.tab, search.text, panel.columns)
        property var place: ({ line: 0, at: 0 })
        readonly property var chosen: panel.lines[panel.place.line]?.items[panel.place.at] ?? null
        readonly property var groups: panel.tab !== "emoji" || search.text !== "" ? [] : [
            { icon: "history", title: "Recently used" }, { icon: "emoji", title: "Smileys & Emotion" }, { icon: "person", title: "People & Body" },
            { icon: "animal", title: "Animals & Nature" }, { icon: "food", title: "Food & Drink" }, { icon: "vehicle", title: "Travel & Places" },
            { icon: "trophy", title: "Activities" }, { icon: "lightbulb", title: "Objects" }, { icon: "heart", title: "Symbols" }, { icon: "flag", title: "Flags" }
        ]
        // The group at the top of the list
        readonly property string group: {
            const top = Math.max(0, list.indexAt(10, list.contentY + 20));
            for (let i = top; i >= 0; i--) {
                if (panel.lines[i]?.title)
                    return panel.lines[i].title;
            }
            return "";
        }

        function start(): void {
            const first = root.source.moved(panel.lines, { line: -1, at: 0 }, 0, 1);
            panel.place = first.line < 0 ? { line: 0, at: 0 } : first;
            list.positionViewAtBeginning();
        }

        function go(dx: int, dy: int): void {
            panel.place = root.source.moved(panel.lines, panel.place, dx, dy);
            list.positionViewAtIndex(panel.place.line, ListView.Contain);
        }

        implicitWidth: 360
        implicitHeight: 420
        width: 360
        height: 420
        color: Looks.colors.bgPanelBody
        onLinesChanged: Qt.callLater(panel.start)
        Component.onCompleted: search.forceActiveFocus()

        Keys.onPressed: event => {
            event.accepted = true;
            if (event.key === Qt.Key_Escape)
                root.dismiss();
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
                panel.go(0, event.key === Qt.Key_Up ? -1 : 1);
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && panel.chosen) {
                root.source.write(panel.chosen);
                root.dismiss();
            } else
                event.accepted = false;
        }

        Row {
            x: 8
            y: 6
            spacing: 4

            Repeater {
                model: [{ id: "emoji", icon: "emoji", text: "Emoji" }, { id: "kaomoji", icon: "kaomoji", text: "Kaomoji" }, { id: "symbols", icon: "math-symbols", text: "Symbols" }]

                WPanelIconButton {
                    id: tab

                    required property var modelData

                    iconName: tab.modelData.icon
                    iconSize: 20
                    onClicked: {
                        search.text = "";
                        panel.tab = tab.modelData.id;
                    }

                    Rectangle {
                        visible: panel.tab === tab.modelData.id
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 16
                        height: 3
                        radius: 1.5
                        color: Looks.colors.accent
                    }

                    WToolTip {
                        text: root.tr(tab.modelData.text)
                    }
                }
            }
        }

        WPanelIconButton {
            anchors.right: parent.right
            anchors.rightMargin: 8
            y: 10
            implicitWidth: 32
            implicitHeight: 32
            iconName: "dismiss"
            iconSize: 12
            genuine: true
            onClicked: root.dismiss()
        }

        WTextField {
            id: search

            x: 12
            y: 54
            width: parent.width - 24
            focus: true
            leftPadding: 34
            placeholderText: root.tr("Search emoji and symbols")
            // Left and right belong to the emoji
            Keys.onLeftPressed: panel.go(-1, 0)
            Keys.onRightPressed: panel.go(1, 0)

            FluentIcon {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                icon: "search"
                implicitSize: 16
                color: Looks.colors.subfg
            }
        }

        WText {
            anchors.centerIn: list
            visible: search.text !== "" && panel.lines.length === 0
            text: root.tr("Nothing found")
            color: Looks.colors.subfg
        }

        WListView {
            id: list

            anchors {
                fill: parent
                topMargin: 94
                leftMargin: 12
                rightMargin: 12
                bottomMargin: 44
            }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: panel.lines

            delegate: Item {
                id: line

                required property var modelData
                required property int index

                width: ListView.view.width
                height: line.modelData.title ? 34 : 42

                WText {
                    x: 4
                    visible: line.modelData.title !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr(line.modelData.title)
                    font.weight: Looks.font.weight.strong
                }

                Repeater {
                    model: line.modelData.items

                    Rectangle {
                        id: cell

                        required property var modelData
                        required property int index
                        readonly property bool current: panel.place.line === line.index && panel.place.at === cell.index

                        x: cell.index * line.width / panel.columns + 1
                        width: line.width / panel.columns - 2
                        height: 40
                        radius: Looks.radius.medium
                        color: area.pressed ? Looks.colors.bg2Active : area.containsMouse ? Looks.colors.bg2Hover : panel.columns === 2 ? Looks.colors.bg2 : "transparent"
                        border.width: cell.current ? 2 : 0
                        border.color: Looks.colors.fg

                        Text {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 8)
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 7
                            text: cell.modelData[0]
                            textFormat: Text.PlainText
                            color: Looks.colors.fg
                            font.pixelSize: panel.columns === 2 ? 13 : 24
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: panel.place = { line: line.index, at: cell.index }
                            onClicked: root.source.write(cell.modelData)
                        }
                    }
                }
            }
        }

        // The groups; without them the name of what is chosen
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 44
            color: Looks.colors.bgPanelFooter

            Row {
                anchors.centerIn: parent

                Repeater {
                    model: panel.groups.filter(g => g.icon !== "history" || root.source.recent.length > 0)

                    WPanelIconButton {
                        id: jump

                        required property var modelData

                        implicitWidth: 34
                        implicitHeight: 34
                        iconName: jump.modelData.icon
                        iconSize: 18
                        onClicked: list.positionViewAtIndex(panel.lines.findIndex(l => l.title === jump.modelData.title), ListView.Beginning)

                        Rectangle {
                            visible: panel.group === jump.modelData.title
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            width: 16
                            height: 3
                            radius: 1.5
                            color: Looks.colors.accent
                        }

                        WToolTip {
                            text: root.tr(jump.modelData.title)
                        }
                    }
                }
            }

            WText {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32
                visible: panel.groups.length === 0
                elide: Text.ElideRight
                text: panel.chosen?.[1] ?? ""
                color: Looks.colors.subfg
            }
        }
    }
}
