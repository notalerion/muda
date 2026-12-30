// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml (`search`)
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property alias input: field
    property alias text: field.text
    property string hint: ""
    property var chips: []
    property int at: 0
    signal picked(int index)

    height: 66
    radius: Theme.corner(33)
    color: Theme.tile("panels")

    Icon {
        id: lens

        x: 24
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0349}"
        color: Theme.grey
        font.pixelSize: 22
    }

    TextInput {
        id: field

        anchors { left: lens.right; leftMargin: 16; right: row.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
        font { family: Theme.ui; pixelSize: 22 }
        color: Theme.fg
        selectionColor: Theme.s3
        selectedTextColor: Theme.fg
        clip: true
        focus: true
        cursorDelegate: Rectangle {
            id: caret

            width: 2
            color: Theme.accent
            visible: field.activeFocus

            Timer {
                running: field.activeFocus && root.visible
                interval: 500
                repeat: true
                onTriggered: caret.opacity = 1 - caret.opacity
            }
        }

        Text {
            visible: !field.text
            x: 6
            width: parent.width - 6
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.hint
            font: field.font
            color: Theme.grey
        }
    }

    Row {
        id: row

        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: root.width < 700 ? 0 : 6

        Repeater {
            model: root.chips

            Chip {
                required property string modelData
                required property int index

                text: modelData
                on: root.at === index
                onTapped: {
                    root.picked(index);
                    field.forceActiveFocus();
                }
            }
        }
    }
}
