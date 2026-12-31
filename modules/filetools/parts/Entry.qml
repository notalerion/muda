// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: entry

    property alias text: input.text
    property string hint: ""
    property bool secret: false

    signal accepted()

    function take(): void {
        input.forceActiveFocus();
    }

    implicitWidth: 180
    implicitHeight: Style.shape.control
    radius: Style.shape.field
    color: Style.control
    border.width: Style.borders || input.activeFocus ? 1 : 0
    border.color: input.activeFocus && !Style.borders ? Style.mark : Style.stroke
    clip: true

    // Windows marks the field in use with a line below
    Rectangle {
        visible: Style.borders && input.activeFocus
        anchors.bottom: parent.bottom
        width: parent.width
        height: 2
        color: Style.accentColor
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        activeFocusOnTab: true
        selectByMouse: true
        clip: true
        color: Style.text
        selectionColor: Style.accentColor
        selectedTextColor: Style.accentInk
        echoMode: entry.secret ? TextInput.Password : TextInput.Normal
        font.family: Style.font
        font.pixelSize: Style.shape.text
        onAccepted: entry.accepted()

        Word {
            visible: input.text === ""
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            soft: true
            text: entry.hint
        }
    }
}
