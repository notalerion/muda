// SPDX-License-Identifier: GPL-3.0-or-later
// Win + . , see README.md
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var source: root.services.emoji

    slot: "emoji"
    keyboard: !root.source.busy

    card: Rectangle {
        id: panel

        readonly property var groups: choice.tab !== "emoji" || choice.searching ? [] : [
            { icon: "history", title: "Recently used" }, { icon: "emoji", title: "Smileys & Emotion" }, { icon: "person", title: "People & Body" },
            { icon: "animal", title: "Animals & Nature" }, { icon: "food", title: "Food & Drink" }, { icon: "vehicle", title: "Travel & Places" },
            { icon: "trophy", title: "Activities" }, { icon: "lightbulb", title: "Objects" }, { icon: "heart", title: "Symbols" }, { icon: "flag", title: "Flags" }
        ]
        // The group at the top of the list
        readonly property string group: {
            const top = Math.max(0, list.indexAt(10, list.contentY + 20));
            for (let i = top; i >= 0; i--) {
                if (choice.lines[i]?.title)
                    return choice.lines[i].title;
            }
            return "";
        }

        EmojiChoice {
            id: choice

            source: root.source
            field: search
            list: list
            emojiInLine: 8
            facesInLine: 2
            tabTurns: false
            onDone: root.dismiss()
        }

        implicitWidth: 360
        implicitHeight: 420
        width: 360
        height: 420
        color: Looks.colors.bgPanelBody
        Keys.onPressed: event => choice.press(event)

        Row {
            x: 8
            y: 6
            spacing: 4

            Repeater {
                model: choice.tabs

                WPanelIconButton {
                    id: tab

                    required property var modelData

                    iconName: tab.modelData.id === "symbols" ? "math-symbols" : tab.modelData.id
                    iconSize: 20
                    onClicked: choice.show(tab.modelData.id)

                    Rectangle {
                        visible: choice.tab === tab.modelData.id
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
            Keys.onPressed: event => choice.press(event)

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
            visible: choice.unmatched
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
            model: choice.lines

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
                        readonly property bool current: choice.isAt(line.index, cell.index)

                        x: cell.index * line.width / choice.columns + 1
                        width: line.width / choice.columns - 2
                        height: 40
                        radius: Looks.radius.medium
                        color: area.pressed ? Looks.colors.bg2Active : area.containsMouse ? Looks.colors.bg2Hover : choice.faces ? Looks.colors.bg2 : "transparent"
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
                            font.pixelSize: choice.faces ? 13 : 24
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: choice.place = { line: line.index, at: cell.index }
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
                    model: panel.groups.filter(group => choice.lines.some(line => line.title === group.title))

                    WPanelIconButton {
                        id: jump

                        required property var modelData

                        implicitWidth: 34
                        implicitHeight: 34
                        iconName: jump.modelData.icon
                        iconSize: 18
                        onClicked: list.positionViewAtIndex(choice.lines.findIndex(l => l.title === jump.modelData.title), ListView.Beginning)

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
                text: choice.chosen?.[1] ?? ""
                color: Looks.colors.subfg
            }
        }
    }
}
