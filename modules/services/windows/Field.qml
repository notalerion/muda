// SPDX-License-Identifier: GPL-3.0-or-later
// Search field: Escape empties it, then lets go
import QtQuick
import "../kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string icon: ""
    property string placeholder: ""
    property string clearText: ""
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
    color: ui.dark ? (input.activeFocus ? "#1f1f1f" : "#0fffffff") : (input.activeFocus ? "#ffffff" : "#b3ffffff")
    border.width: 1
    border.color: ui.controlStroke

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 4
        height: input.activeFocus ? 2 : 1
        color: input.activeFocus ? root.ui.accentColor : root.ui.dark ? "#9a9a9a" : "#868686"
    }

    Glyph {
        visible: root.icon !== ""
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        size: 14
        name: root.icon
        color: root.ui.dim
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: root.icon ? 38 : 10
        anchors.rightMargin: clear.visible ? 34 : 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: root.ui.text
        selectionColor: root.ui.accentColor
        selectByMouse: true
        activeFocusOnTab: true
        Accessible.role: Accessible.EditableText
        Accessible.name: root.placeholder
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

        Kit.Words {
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

    PushButton {
        id: clear

        visible: input.text !== ""
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 24
        ui: root.ui
        flat: true
        bare: true
        activeFocusOnTab: false
        glyph: "dismiss"
        glyphSize: 10
        text: root.clearText
        onClicked: {
            input.text = "";
            root.edited("");
            input.forceActiveFocus();
        }
    }
}
