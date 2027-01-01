// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts: search, and a click on a key gives it another one. The default style uses it too.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"
import qs.pieces

KeyPanel {
    id: root

    readonly property var source: root.services.shortcuts

    slot: "shortcuts"

    card: Item {
        id: panel

        readonly property ShortcutChoice choice: ShortcutChoice {
            source: root.source
            open: root.open
            tr: root.tr
            typed: search.text
        }

        width: Math.min(720, root.width - 32)
        height: Math.min(680, root.height - 80)
        focus: true
        Component.onCompleted: search.input.forceActiveFocus()

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => panel.choice.press(event)

        // While waiting, the search box must not take the key
        Item {
            id: catcher

            focus: panel.choice.waiting
            onFocusChanged: {
                if (!catcher.focus)
                    search.input.forceActiveFocus();
            }
        }

        KeyText {
            x: 24
            y: 28
            text: root.tr("Shortcuts")
            px: 14
        }

        KeySearch {
            id: search

            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 18
            width: 300
            hint: root.tr("Search")
        }

        ListView {
            id: list

            anchors {
                fill: parent
                topMargin: 74
                leftMargin: 20
                rightMargin: 20
                bottomMargin: 20
            }
            clip: true
            spacing: 4
            model: panel.choice.model
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: row

                required property var modelData

                width: ListView.view.width
                height: row.modelData.heading ? 34 : row.modelData.note !== "" ? 64 : 46
                radius: 16
                color: row.modelData.heading ? "transparent" : rowArea.containsMouse || row.modelData.asks !== "" ? Theme.s3 : Theme.s2

                KeyText {
                    x: row.modelData.heading ? 4 : 16
                    y: row.modelData.heading ? 14 : 23 - height / 2
                    width: parent.width - keys.width - 90
                    elide: Text.ElideRight
                    text: row.modelData.text
                    color: row.modelData.heading || row.modelData.more ? Theme.grey : Theme.fg
                    px: row.modelData.heading ? 10 : 12
                }

                KeyText {
                    x: 16
                    y: 40
                    visible: row.modelData.note !== ""
                    text: row.modelData.note
                    color: Theme.red
                    px: 9
                }

                MouseArea {
                    id: rowArea

                    anchors.fill: parent
                    enabled: !row.modelData.heading
                    hoverEnabled: true
                    onClicked: {
                        panel.choice.choose(row.modelData.id);
                        if (panel.choice.waiting)
                            catcher.forceActiveFocus();
                    }
                }

                KeyIcon {
                    anchors.right: keys.left
                    anchors.rightMargin: 4
                    y: 5
                    visible: row.modelData.changed
                    name: "update"
                    symbol: "undo"
                    size: 14
                    onPressed: root.source.reset(row.modelData.id)
                }

                Row {
                    id: keys

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 9
                    spacing: 4

                    KeyText {
                        visible: row.modelData.asks !== ""
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                        text: row.modelData.asks
                        color: Theme.accent
                        px: 11
                    }

                    Repeater {
                        model: row.modelData.keys

                        Rectangle {
                            id: cap

                            required property string modelData

                            width: Math.max(28, capText.implicitWidth + 16)
                            height: 28
                            radius: 8
                            color: Theme.bg
                            border.width: 1
                            border.color: Theme.mute

                            KeyText {
                                id: capText

                                anchors.centerIn: parent
                                text: cap.modelData
                                px: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
