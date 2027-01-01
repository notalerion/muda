// SPDX-License-Identifier: GPL-3.0-or-later
// The search box of the panels a key opens
import QtQuick
import "glyph"

Rectangle {
    id: root

    property alias input: input
    property alias text: input.text
    property string hint: ""

    height: 40
    radius: 20
    color: Theme.s2

    KeyIcon {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        button: false
        size: 15
        name: "search"
    }

    KeyText {
        x: 42
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === ""
        text: root.hint
        color: Theme.grey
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
        color: Theme.fg
        selectionColor: Theme.accent
        font.family: Theme.words
        font.pixelSize: 14
    }
}
