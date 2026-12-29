// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A name and a text box; `secret` hides what is typed
Item {
    id: root

    property var kit: null
    property string title: ""
    property string hint: ""
    property bool secret: false
    property bool wrong: false
    property alias text: input.text
    property alias input: input

    signal accepted

    width: parent?.width ?? 0
    height: 54

    Text {
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 330
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.kit?.fg ?? "#f2f2f2"
        font.family: root.kit?.fontFamily ?? "Space Grotesk"
        font.pixelSize: 14
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 280
        height: 34
        radius: 12
        color: root.kit?.inputBg ?? "#0a0a0a"
        border.width: 1
        border.color: (root.wrong ? root.kit?.danger : input.activeFocus ? root.kit?.inputFocusBorder : root.kit?.inputBorder) ?? "#2a2a2a"

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            activeFocusOnTab: true
            selectByMouse: true
            echoMode: root.secret ? TextInput.Password : TextInput.Normal
            inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
            color: root.kit?.fg ?? "#f2f2f2"
            selectionColor: root.kit?.accent ?? "#d71921"
            font.family: root.kit?.monoFont ?? "Space Mono"
            font.pixelSize: 13
            onAccepted: root.accepted()

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                text: root.hint
                color: root.kit?.mutedFg ?? "#5c5c5c"
                font: input.font
            }
        }
    }
}
