// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.modules.nexus
import qs.pieces

Item {
    id: root

    property alias text: input.text
    property alias input: input
    property string hint: ""
    property string icon: ""
    property bool secret: false

    // Enter is for this field only, not for the page
    property bool keepsEnter: root.secret

    signal accepted

    function clear(): void {
        Secret.wipe(input);
    }

    Keys.onReturnPressed: event => event.accepted = root.keepsEnter
    Keys.onEnterPressed: event => event.accepted = root.keepsEnter

    implicitWidth: 280
    implicitHeight: box.height + (note.visible ? note.height + 6 : 0)

    Rectangle {
        id: box

        width: parent.width
        height: Look.windows ? 32 : 40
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

            Accessible.role: Accessible.EditableText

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

    LookText {
        id: note

        anchors.top: box.bottom
        anchors.topMargin: 6
        width: parent.width
        visible: root.secret && input.activeFocus && text !== ""
        text: SettingsKit.services?.layouts.passwordNote ?? ""
    }
}
