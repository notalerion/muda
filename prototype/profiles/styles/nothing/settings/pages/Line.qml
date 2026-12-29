// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Picture, two lines and words at the right that do something. actions: [{ text, run, off, bad }]
Rectangle {
    id: root

    property var kit: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    property string value: ""
    property bool bad: false
    property bool lit: false
    property bool clickable: false
    property var actions: []

    signal clicked

    width: parent?.width ?? 0
    height: Math.max(58, words.height + 24)
    radius: root.kit?.cardRadius ?? 16
    color: area.containsMouse ? (root.kit?.cardHover ?? "#1a1a1a") : "transparent"

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    SettingsIcon {
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        size: 18
        name: root.icon
        color: root.kit?.fg ?? "#f2f2f2"
        accentColor: root.kit?.accent ?? "#d71921"
    }

    Column {
        id: words

        x: root.icon === "" ? 18 : 50
        anchors.verticalCenter: parent.verticalCenter
        width: ending.x - x - 14
        spacing: 2

        Text {
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.kit?.fg ?? "#f2f2f2"
            font.family: root.kit?.fontFamily ?? "Space Grotesk"
            font.pixelSize: 14
            font.weight: Font.Medium
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.sub
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: (root.bad ? root.kit?.danger : root.kit?.subfg) ?? "#8c8c8c"
            font.family: root.kit?.fontFamily ?? "Space Grotesk"
            font.pixelSize: 12
        }
    }

    Row {
        id: ending

        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: root.value
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignRight
            color: root.kit?.subfg ?? "#8c8c8c"
            font.family: root.kit?.monoFont ?? "Space Mono"
            font.pixelSize: 12
        }

        Repeater {
            model: root.actions

            Pill {
                required property var modelData

                kit: root.kit
                text: modelData.text
                enabled: !modelData.off
                bad: Boolean(modelData.bad)
                onClicked: modelData.run()
            }
        }
    }
}
