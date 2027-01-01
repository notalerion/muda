// SPDX-License-Identifier: GPL-3.0-or-later
// New: glyph-rice asks for words only in its panels (net/, vpn/); this is its pill with a dark place to write in
import QtQuick
import ".."

PillRow {
    id: root

    property string title: ""
    property string hint: ""
    property bool wrong: false
    property real fieldWidth: 300
    property alias input: input
    property alias text: input.text

    readonly property real titleWidth: root.title === "" ? 6 : root.span(root.title) + 48
    readonly property real boxWidth: Math.min(root.fieldWidth, Math.max(160, root.room - root.titleWidth - 6))
    readonly property real headWidth: Math.min(root.titleWidth, Math.max(6, root.room - root.boxWidth - 6))

    pillWidth: root.headWidth + root.boxWidth + 6
    focused: input.activeFocus

    GlyphLabel {
        x: 28
        width: root.headWidth - 40
        visible: root.title !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        elide: Text.ElideRight
        color: root.focused ? root.fg : root.grey
    }
    Rectangle {
        x: root.headWidth
        y: 6
        width: parent.width - x - 6
        height: 52
        radius: 26
        color: root.kit.bg
        border.width: root.wrong ? 2 : 0
        border.color: root.danger

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            enabled: root.usable
            activeFocusOnTab: true
            selectByMouse: true
            color: root.fg
            selectionColor: root.accent
            selectedTextColor: "#ffffff"
            font.family: root.kit.monoFont
            font.pixelSize: root.kit.text(14)

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === "" && input.preeditText === ""
                text: root.hint
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.grey
                font: input.font
            }
        }
    }
}
