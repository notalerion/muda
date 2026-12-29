// SPDX-License-Identifier: GPL-3.0-or-later
// One line to type in. `accepted` with Enter
import QtQuick

Rectangle {
    id: root

    property alias text: input.text
    property string hint: ""
    property alias input: input

    signal accepted(text: string)

    implicitWidth: 160
    implicitHeight: 30
    radius: Math.min(height / 2, Kit.look.windows ? 4 : 12)
    color: Kit.look.tile
    border.width: 1
    border.color: input.activeFocus ? Kit.look.accent : Kit.look.line

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        color: Kit.look.fg
        selectionColor: Kit.look.accent
        selectedTextColor: Kit.look.accentInk
        font.family: Kit.look.font
        font.pixelSize: Kit.look.px
        onAccepted: root.accepted(text)
    }

    Txt {
        anchors.fill: input
        visible: input.text === ""
        sub: true
        text: root.hint
    }
}
