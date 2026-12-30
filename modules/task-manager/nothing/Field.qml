// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string placeholder: ""
    property alias text: input.text
    signal edited(value: string)
    signal accepted

    function release(): void {
        input.focus = false;
    }

    function begin(first: string): void {
        input.forceActiveFocus();
        input.text = first;
        root.edited(first);
    }

    function focusInput(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    height: 32
    radius: 16
    color: ui.card
    border.width: 1
    border.color: input.activeFocus ? ui.text : ui.line

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: root.ui.text
        selectionColor: root.ui.text
        selectedTextColor: root.ui.base
        font.family: root.ui.font
        font.pixelSize: 13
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
            color: root.ui.dim
            text: root.placeholder
        }
    }
}
