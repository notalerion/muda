// SPDX-License-Identifier: GPL-3.0-or-later
// A field for one line of text, with the accent under it while it is written in
// New: properties.qml, system.qml, notepad/Finder.qml and calculator/Dates.qml each had it
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string value: ""
    property alias text: input.text
    property alias input: input
    property string hint: ""
    property int size: 14
    property int pad: 8
    property bool wrong: false
    property color restLine: "transparent"
    signal edited
    signal accepted

    function take(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    onValueChanged: if (input.text !== value) input.text = value

    implicitWidth: 200
    implicitHeight: 32
    radius: 4
    color: ui.control
    border.color: wrong ? ui.look.shade("bad", "#c42b1c", "#c42b1c") : ui.stroke

    Rectangle {
        readonly property bool written: input.activeFocus && !input.readOnly

        anchors.bottom: parent.bottom
        x: Math.floor(root.radius / 2)
        width: parent.width - 2 * x
        height: written ? 2 : 1
        color: written ? root.ui.accentColor : root.restLine
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: root.pad
        anchors.rightMargin: root.pad
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        activeFocusOnTab: true
        color: root.ui.text
        selectionColor: root.ui.accentColor
        selectedTextColor: root.ui.accentInk
        font.family: root.ui.font
        font.pixelSize: root.size
        renderType: Text.NativeRendering
        onTextEdited: root.edited()
        onAccepted: root.accepted()

        Words {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text === ""
            ui: root.ui
            size: root.size
            color: root.ui.dim
            text: root.hint
        }

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }
}
