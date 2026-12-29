// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A card that opens to show the rows put in it
Rectangle {
    id: root

    property var page: null
    property string icon: ""
    // A coloured picture instead of the icon
    property string picture: ""
    property string title: ""
    property string sub: ""
    property string value: ""
    property bool open: false
    default property alias rows: body.data

    width: root.page?.width ?? 0
    height: 68 + (root.open ? body.implicitHeight : 0)
    radius: root.page?.kit?.cardRadius ?? 4
    color: root.page?.kit?.cardColor ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"
    // An open list lies over the cards below
    z: root.open ? 5 : 0

    Rectangle {
        width: parent.width
        height: 68
        radius: root.radius
        color: area.pressed ? (root.page?.kit?.cardPressed ?? "#08ffffff") : area.containsMouse ? (root.page?.kit?.rowHover ?? "#08ffffff") : "transparent"
    }

    Image {
        x: 16
        y: 22
        width: 24
        height: 24
        visible: root.picture !== ""
        source: root.picture
        sourceSize: Qt.size(48, 48)
        fillMode: Image.PreserveAspectFit
    }

    SettingsIcon {
        x: 18
        y: 24
        visible: root.picture === ""
        size: 20
        name: root.page?.kit?.icon(root.icon) ?? ""
        color: root.page?.kit?.fg ?? "#ffffff"
    }

    Column {
        x: 58
        y: 34 - height / 2
        width: value.x - 74
        spacing: 2

        Label {
            page: root.page
            width: parent.width
            text: root.title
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
        x: root.width - 50 - width
        y: 34 - height / 2
        text: root.value
        soft: true
    }

    SettingsIcon {
        x: root.width - 30
        y: 28
        size: 12
        name: root.open ? "chevron_up" : "chevron_down"
        color: root.page?.kit?.subfg ?? "#c5c5c5"
    }

    MouseArea {
        id: area

        width: parent.width
        height: 68
        hoverEnabled: true
        onClicked: root.open = !root.open
    }

    Column {
        id: body

        y: 68
        width: root.width
        visible: root.open
    }
}
