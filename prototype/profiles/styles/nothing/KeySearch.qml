// SPDX-License-Identifier: GPL-3.0-or-later
// The search box of the panels a key opens
import QtQuick

Rectangle {
    id: root

    required property var tokens
    required property var theme
    property alias input: input
    property alias text: input.text
    property string hint: ""

    height: 40
    radius: 20
    color: root.theme.s2

    KeyIcon {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        tokens: root.tokens
        theme: root.theme
        button: false
        size: 15
        name: "search"
    }

    KeyText {
        x: 42
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === ""
        tokens: root.tokens
        text: root.hint
        color: root.theme.grey
        px: 12
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 42
        anchors.rightMargin: 16
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        focus: true
        color: root.theme.fg
        selectionColor: root.theme.accent
        font.family: root.tokens?.plain ? root.tokens.fontFamily : root.theme.fonts.mono
        font.pixelSize: 14
    }
}
