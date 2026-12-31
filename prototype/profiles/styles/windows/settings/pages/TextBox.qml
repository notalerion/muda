// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property var page: null
    property alias text: field.text
    property string hint: ""
    property bool wrong: false

    signal accepted

    implicitWidth: 240
    implicitHeight: 32
    radius: 4
    color: root.page?.kit?.inputBg ?? "#2a2a2a"
    border.width: 1
    border.color: root.wrong ? "#c42b1c" : root.page?.kit?.inputBorder ?? "#3d3d3d"

    // Windows marks the field that has the focus with a line of the accent below
    Rectangle {
        anchors.bottom: parent.bottom
        x: 2
        width: parent.width - 4
        height: field.activeFocus ? 2 : 1
        color: (field.activeFocus ? root.page?.kit?.accent : root.page?.kit?.mutedFg) ?? "#9a9a9a"
    }
    Label {
        anchors.fill: field
        page: root.page
        visible: field.text === ""
        verticalAlignment: Text.AlignVCenter
        text: root.hint
        soft: true
    }
    TextInput {
        id: field

        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        maximumLength: 100
        color: root.page?.kit?.fg ?? "#ffffff"
        selectionColor: root.page?.kit?.accent ?? "#4cc2ff"
        font.family: root.page?.kit?.fontFamily ?? "Noto Sans"
        font.pixelSize: 14
        onAccepted: root.accepted()

        HoverHandler {
            cursorShape: Qt.IBeamCursor
        }
    }
}
