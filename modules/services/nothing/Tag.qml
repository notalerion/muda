// SPDX-License-Identifier: GPL-3.0-or-later
// A word that is a button: small capitals for sorting and groups, dots for the pages
import QtQuick
import "parts" as Parts

Item {
    id: root

    property var ui: null
    property string text: ""
    property string mark: ""            // an arrow or a number behind the word
    property bool current: false
    property bool dots: false
    signal clicked

    implicitWidth: words.implicitWidth + (after.visible ? after.implicitWidth + 6 : 0)
    implicitHeight: dots ? 32 : 24
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: mark ? `${text} ${mark}` : text
    Accessible.checked: current
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    Text {
        id: words

        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        color: root.current || mouse.containsMouse ? root.ui.text : root.ui.dim
        font.family: root.dots ? root.ui.dotFont : root.ui.monoFont
        font.pixelSize: root.dots ? 24 : 11
        font.weight: root.dots ? Font.Black : Font.Normal
        font.letterSpacing: root.dots ? 0 : 0.6
        font.capitalization: Font.AllUppercase
        text: root.text
    }

    Parts.Words {
        id: after

        visible: text !== ""
        anchors.left: words.right
        anchors.leftMargin: 6
        y: root.dots ? 2 : (parent.height - height) / 2
        ui: root.ui
        size: 11
        mono: true
        color: root.current ? root.ui.text : root.ui.dim
        text: root.mark
    }

    Rectangle {
        visible: root.activeFocus
        anchors.fill: parent
        anchors.margins: -5
        radius: 8
        color: "transparent"
        border.color: root.ui.dim
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
