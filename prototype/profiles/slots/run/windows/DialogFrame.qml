// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

// A classic window: title bar with X, white (or dark) field, grey strip with the buttons
Item {
    id: root

    property string title: ""
    property url icon: ""
    property int fieldHeight: 100
    property alias field: field.data
    property alias buttons: strip.data

    signal closed

    height: 31 + root.fieldHeight + 56

    WRectangularShadow {
        target: frame
    }

    Rectangle {
        id: frame

        anchors.fill: parent
        radius: Looks.radius.large
        color: Looks.contrast ? Looks.colors.bg0Base : Looks.tinted(Looks.dark ? "#202020" : "#F0F0F0")
        border.width: 1
        border.color: Looks.contrast ? Looks.colors.line : Looks.dark ? "#4A4A4A" : "#B8B8B8"

        MouseArea {
            anchors.fill: parent
        }

        Rectangle {
            x: 1
            y: 1
            width: parent.width - 2
            height: 30
            topLeftRadius: 7
            topRightRadius: 7
            color: Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#202020" : "#FFFFFF"

            Image {
                x: 9
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                sourceSize: Qt.size(32, 32)
                source: root.icon
            }
            WText {
                x: root.icon.toString() !== "" ? 32 : 11
                anchors.verticalCenter: parent.verticalCenter
                text: root.title
            }
            CloseButton {
                anchors.right: parent.right
                width: 45
                height: 30
                implicitWidth: 45
                implicitHeight: 30
                onClicked: root.closed()
            }
        }

        Rectangle {
            id: field

            x: 1
            y: 31
            width: parent.width - 2
            height: root.fieldHeight
            color: Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#2B2B2B" : "#FFFFFF"
        }

        Row {
            id: strip

            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.bottom
            anchors.verticalCenterOffset: -28
            spacing: 8
        }
    }
}
