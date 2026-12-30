// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property alias text: input.text
    property alias input: input
    property string hint: ""
    property string icon: ""
    property bool secret: false

    // Enter is for this field only, not for the page
    property bool keepsEnter: root.secret

    signal accepted

    Keys.onReturnPressed: event => event.accepted = root.keepsEnter
    Keys.onEnterPressed: event => event.accepted = root.keepsEnter

    implicitWidth: 280
    implicitHeight: Look.windows ? 32 : 40
    radius: Look.windows ? 4 : height / 2
    color: Look.field
    border.width: 1
    border.color: input.activeFocus ? (Look.nothing ? Look.fg : Look.accent) : Look.fieldLine

    LookIcon {
        id: mark

        visible: root.icon !== ""
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        color: Look.subfg
        size: 16
    }
    TextInput {
        id: input

        anchors {
            fill: parent
            leftMargin: root.icon !== "" ? 38 : 14
            rightMargin: 14
        }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Look.fg
        selectionColor: Look.accent
        selectedTextColor: Look.accentFg
        selectByMouse: true
        activeFocusOnTab: true
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        font.family: Look.font
        font.pixelSize: Look.text
        onAccepted: root.accepted()

        LookText {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            soft: true
            text: root.hint
        }
    }
}
