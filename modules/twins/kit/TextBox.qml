// SPDX-License-Identifier: GPL-3.0-or-later
// From: InputBox.qml here, Field.qml of services and of task-manager. What a field for one line does; the look comes from who takes it
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string placeholder: ""
    property int size: 14
    property int leftPad: 10
    property int rightPad: leftPad
    property bool emptiesByEscape: true
    property color mark: ui.accentColor
    property color markInk: ui.accentInk
    property alias text: input.text
    property alias input: input
    signal edited(value: string)
    signal accepted

    function release(): void {
        input.focus = false;
    }

    function begin(first: string): void {
        input.forceActiveFocus();
        root.write(first);
    }

    function focusInput(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    function write(value: string): void {
        input.text = value;
        root.edited(value);
    }

    implicitHeight: 32

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: root.leftPad
        anchors.rightMargin: root.rightPad
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        activeFocusOnTab: true
        color: root.ui.text
        selectionColor: root.mark
        selectedTextColor: root.markInk
        font.family: root.ui.font
        font.pixelSize: root.size
        renderType: Text.NativeRendering
        Accessible.role: Accessible.EditableText
        Accessible.name: root.placeholder
        onTextEdited: root.edited(text)
        onAccepted: root.accepted()
        Keys.onEscapePressed: event => {
            event.accepted = root.emptiesByEscape && text !== "";
            if (event.accepted)
                root.write("");
        }

        Words {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text === ""
            ui: root.ui
            size: root.size
            color: root.ui.dim
            text: root.placeholder
        }

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }
}
