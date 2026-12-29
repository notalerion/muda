// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import ".."

// A line of a tree: arrow, picture, name
Rectangle {
    id: root

    property var page: null
    property int level: 0
    property bool folder: false
    property bool open: false
    property bool marked: false
    property string icon: ""
    property string picture: ""
    property string text: ""

    signal clicked

    width: parent?.width ?? 0
    height: 30
    radius: 4
    color: root.marked || area.containsMouse ? (root.page?.kit?.rowHover ?? "#08ffffff") : "transparent"

    SettingsIcon {
        x: root.level * 28 - 18
        anchors.verticalCenter: parent.verticalCenter
        visible: root.folder
        size: 12
        name: root.open ? "chevron_down" : "chevron_right"
        color: root.page?.kit?.subfg ?? "#c5c5c5"
    }
    SettingsMark {
        page: root.page
        x: root.level * 28 + 4
        name: root.icon
        picture: root.picture
    }
    Label {
        page: root.page
        x: root.level * 28 + 32
        width: parent.width - x - 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        textFormat: Text.PlainText
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
