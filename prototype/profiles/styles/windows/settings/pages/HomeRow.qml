// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import ".."

Rectangle {
    id: root

    property var page: null
    property string icon: ""
    property string picture: ""
    property string title: ""
    property string value: ""

    signal opened

    width: parent?.width ?? 0
    height: 44
    radius: 4
    color: (area.pressed ? root.page?.kit?.cardPressed : area.containsMouse ? root.page?.kit?.cardHover : "transparent") ?? "transparent"

    Image {
        x: 2
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        sourceSize.width: 48
        sourceSize.height: 48
        source: root.picture
        visible: root.picture !== ""
        fillMode: Image.PreserveAspectFit
    }
    SettingsIcon {
        visible: root.picture === ""
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        name: root.page?.kit?.icon(root.icon) ?? ""
        size: 20
        color: root.page?.kit?.fg ?? "#ffffff"
    }
    Label {
        x: 40
        page: root.page
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - info.width - 40
        text: root.title
    }
    Label {
        id: info

        page: root.page
        anchors.right: parent.right
        anchors.rightMargin: 32
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width * 0.45)
        text: root.value
        soft: true
        font.pixelSize: 12
    }
    SettingsIcon {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron_right"
        size: 12
        color: root.page?.kit?.subfg ?? "#c5c5c5"
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.opened()
    }
}
