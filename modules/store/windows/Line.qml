// SPDX-License-Identifier: GPL-3.0-or-later
// One row of the library, the downloads or the list of programs: icon, name, small words, and what stands at the right
import QtQuick
import "kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string icon: ""
    property string title: ""
    property string words: ""
    property color wordsColor: ui.dim
    property bool lit: true                 // false: cannot be used
    property bool usable: true
    property alias lead: lead.data          // before the icon
    default property alias tools: tools.data
    signal used

    height: 64
    radius: 6
    color: usable && mouse.pressed ? ui.cardPressed : usable && mouse.containsMouse ? ui.cardHover : ui.card
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? ui.text : ui.cardStroke
    activeFocusOnTab: usable
    Accessible.role: Accessible.ListItem
    Accessible.name: `${title}, ${words}`
    Accessible.onPressAction: used()
    Keys.onReturnPressed: if (usable) used()
    Keys.onEnterPressed: if (usable) used()
    Keys.onSpacePressed: if (usable) used()

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: root.usable
        hoverEnabled: true
        onClicked: root.used()
    }

    Row {
        id: lead

        x: 16
        anchors.verticalCenter: parent.verticalCenter
        rightPadding: children.length ? 14 : 0
    }

    AppIcon {
        id: picture

        x: 16 + (lead.children.length ? lead.width : 0)
        anchors.verticalCenter: parent.verticalCenter
        opacity: root.lit ? 1 : 0.5
        ui: root.ui
        size: 36
        source: root.icon
    }

    Column {
        x: picture.x + 52
        width: Math.max(0, tools.x - x - 12)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Kit.Words {
            width: parent.width
            ui: root.ui
            size: 14
            color: root.lit ? root.ui.text : root.ui.off
            text: root.title
        }

        Kit.Words {
            visible: text !== ""
            width: parent.width
            ui: root.ui
            color: root.lit ? root.wordsColor : root.ui.off
            text: root.words
        }
    }

    Row {
        id: tools

        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
