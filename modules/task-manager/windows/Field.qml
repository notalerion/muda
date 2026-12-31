// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string icon: ""
    property string placeholder: ""
    property alias text: input.text
    signal edited(value: string)
    signal accepted

    function release(): void {
        input.focus = false;
    }

    function focusInput(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    height: 32
    radius: 4
    color: input.activeFocus ? ui.shades.fieldInUse : ui.shades.field
    border.width: 1
    border.color: ui.shades.fieldLine

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 4
        height: input.activeFocus ? 2 : 1
        color: input.activeFocus ? root.ui.accentColor : root.ui.shades.fieldFoot
    }

    Icon {
        visible: root.icon !== ""
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        size: 14
        name: root.icon
        color: root.ui.dim
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: root.icon ? 46 : 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: root.ui.text
        selectionColor: root.ui.accentColor
        selectByMouse: true
        font.family: root.ui.font
        font.pixelSize: 14
        onTextEdited: root.edited(text)
        onAccepted: root.accepted()
        Keys.onEscapePressed: event => {
            if (text === "") {
                event.accepted = false;
                return;
            }
            text = "";
            root.edited("");
        }

        Words {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text === ""
            ui: root.ui
            size: 14
            color: root.ui.dim
            text: root.placeholder
        }

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }
}
