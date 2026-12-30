// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var look: null
    property string hint: ""
    property alias text: field.text
    signal edited(string value)
    signal leave

    function take(): void {
        field.forceActiveFocus();
        field.selectAll();
    }

    function end(): void {
        field.cursorPosition = field.text.length;
    }

    implicitHeight: 48
    radius: height / 2
    color: look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1")
    border.width: field.activeFocus ? 2 : 0
    border.color: look.accentColor

    Symbol {
        id: glass

        x: 16
        anchors.verticalCenter: parent.verticalCenter
        color: root.look.dim
        text: "search"
    }

    TextInput {
        id: field

        x: 48
        width: parent.width - x - (clear.visible ? 48 : 20)
        height: parent.height
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        activeFocusOnTab: true
        color: root.look.text
        selectionColor: root.look.accentColor
        selectedTextColor: root.look.accentInk
        font.family: root.look.font
        font.pixelSize: 15
        onTextEdited: root.edited(text)
        Accessible.role: Accessible.EditableText
        Accessible.name: root.hint
        Keys.onEscapePressed: {
            if (text !== "")
                root.edited("");
            root.leave();
        }
        Keys.onReturnPressed: root.leave()
        Keys.onDownPressed: root.leave()

        Words {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            visible: field.text === ""
            look: root.look
            color: root.look.dim
            font.pixelSize: 15
            text: root.hint
        }
    }

    Press {
        id: clear

        visible: field.text !== ""
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: 36
        look: root.look
        icon: "close"
        says: "Clear search"
        onClicked: {
            root.edited("");
            field.forceActiveFocus();
        }
    }
}
