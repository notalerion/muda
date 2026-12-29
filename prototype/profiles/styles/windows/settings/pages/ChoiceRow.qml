// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// One sound device to choose, inside an Expander: circle, picture, name
InnerRow {
    id: root

    property string picture: ""
    property bool chosen: false

    // The arrow at the right leads to the page of the device
    property bool leads: false

    signal picked
    signal opened

    height: 60
    title: ""

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        color: area.containsMouse ? (root.page?.kit?.rowHover ?? "#08ffffff") : "transparent"
    }
    Rectangle {
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20
        radius: 10
        color: root.chosen ? (root.page?.kit?.accent ?? "#4cc2ff") : "transparent"
        border.width: root.chosen ? 0 : 1
        border.color: root.page?.kit?.switchOffBorder ?? "#9e9e9e"

        Rectangle {
            anchors.centerIn: parent
            visible: root.chosen
            width: area.containsMouse ? 12 : 10
            height: width
            radius: width / 2
            color: root.page?.kit?.accentFg ?? "#000000"
        }
    }
    Image {
        x: 58
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        sourceSize.width: 64
        sourceSize.height: 64
        source: root.picture
        visible: root.picture !== ""
        fillMode: Image.PreserveAspectFit
    }
    Label {
        x: root.picture !== "" ? 104 : 58
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - (root.leads ? 64 : 16)
        page: root.page
        text: root.name
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.picked()
    }
    MenuButton {
        visible: root.leads
        x: parent.width - 48
        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        icon: "chevron_right"
        onPicked: root.opened()
    }

    property string name: ""
}
