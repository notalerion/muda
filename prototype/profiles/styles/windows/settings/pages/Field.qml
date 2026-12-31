// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A text box with the name above it
Column {
    id: root

    property var page: null
    property string label: ""
    property string hint: ""
    property bool secret: false
    property bool wrong: false
    property alias text: input.text
    property alias input: input

    signal accepted

    width: 280
    spacing: 6

    Label {
        page: root.page
        width: parent.width
        visible: text !== ""
        text: root.label
    }

    Rectangle {
        width: parent.width
        height: 32
        radius: 4
        clip: true
        color: root.page?.kit?.inputBg ?? "#2a2a2a"
        border.width: 1
        border.color: root.page?.kit?.inputBorder ?? "#3d3d3d"

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: input.activeFocus || root.wrong ? 2 : 1
            color: root.wrong ? "#c42b1c" : input.activeFocus ? (root.page?.kit?.accent ?? "#4cc2ff") : (root.page?.kit?.inputBottomBorder ?? "#9a9a9a")
        }

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            activeFocusOnTab: true
            selectByMouse: true
            echoMode: root.secret ? TextInput.Password : TextInput.Normal
            inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
            color: root.page?.kit?.fg ?? "#ffffff"
            selectionColor: root.page?.kit?.accent ?? "#4cc2ff"
            selectedTextColor: root.page?.kit?.accentFg ?? "#000000"
            font.family: root.page?.kit?.fontFamily ?? "Noto Sans"
            font.pixelSize: 14
            onAccepted: root.accepted()

            Label {
                anchors.verticalCenter: parent.verticalCenter
                page: root.page
                soft: true
                visible: input.text === ""
                text: root.hint
            }

            HoverHandler {
                cursorShape: Qt.IBeamCursor
            }
        }
    }
}
