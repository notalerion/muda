// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import ".."

// A card with a box to tick
Rectangle {
    id: root

    property var page: null
    property string title: ""
    property string sub: ""
    property string value: ""
    property bool on: false

    signal clicked

    width: root.page?.width ?? 0
    height: root.sub === "" ? 48 : 62
    radius: root.page?.kit?.cardRadius ?? 4
    color: (area.containsMouse ? root.page?.kit?.cardHover : root.page?.kit?.cardColor) ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    Rectangle {
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20
        radius: 4
        color: root.on ? (root.page?.kit?.accent ?? "#4cc2ff") : "transparent"
        border.width: root.on ? 0 : 1
        border.color: root.page?.kit?.switchOffBorder ?? "#9e9e9e"

        SettingsIcon {
            anchors.centerIn: parent
            opacity: root.on ? 1 : 0
            size: 12
            name: "check"
            color: root.page?.kit?.accentFg ?? "#000000"
        }
    }
    Column {
        x: 52
        anchors.verticalCenter: parent.verticalCenter
        width: value.x - x - 16

        Label {
            page: root.page
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
        }
        Label {
            page: root.page
            width: parent.width
            visible: text !== ""
            text: root.sub
            soft: true
            font.pixelSize: 12
        }
    }
    Label {
        id: value

        page: root.page
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: root.value
        soft: true
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
