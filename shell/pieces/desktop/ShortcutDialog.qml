// SPDX-License-Identifier: GPL-3.0-or-later
// New > Shortcut. Windows asks for the place, then for the name; here the name is typed at the icon.
import QtQuick

Question {
    id: root

    signal done(target: string)

    title: root.tr("Create Shortcut")
    onDismissed: root.done("")
    actions: [
        { label: root.tr("Next"), primary: true, enabled: field.text.trim() !== "", run: () => root.done(field.text) },
        { label: root.tr("Cancel"), run: () => root.done("") }
    ]

    Column {
        width: parent.width
        spacing: 8

        Text {
            width: parent.width
            text: root.tr("Type the location of the item: a file, a folder or a web address.")
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            font.family: root.skin.font
            font.pixelSize: 14
            color: root.skin.fg
        }

        Rectangle {
            width: parent.width
            height: 32
            radius: root.skin.plateRadius
            color: root.skin.field
            border.width: 1
            border.color: root.skin.buttonBorder

            TextInput {
                id: field

                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 11
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                focus: true
                font.family: root.skin.font
                font.pixelSize: 14
                color: root.skin.fg
                selectByMouse: true
                selectionColor: root.skin.accent
                selectedTextColor: root.skin.accentInk
                onAccepted: if (text.trim() !== "") root.done(text)
                Component.onCompleted: forceActiveFocus()

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                x: 1
                width: parent.width - 2
                height: 2
                radius: 1
                color: root.skin.accent
            }
        }
    }
}
