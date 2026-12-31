// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Row {
    id: tick

    property string text: ""
    property bool on: false

    spacing: 10
    activeFocusOnTab: true
    Keys.onSpacePressed: tick.on = !tick.on

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20
        radius: Style.corner(height)
        color: tick.on ? Style.accentColor : "transparent"
        border.width: tick.on ? 0 : 1
        border.color: tick.activeFocus ? Style.text : Style.dim

        Rectangle {
            visible: tick.on && !Style.borders
            anchors.centerIn: parent
            width: 8
            height: 8
            radius: 4
            color: Style.dots ? Style.mark : Style.accentInk
        }

        Image {
            visible: tick.on && Style.borders
            anchors.centerIn: parent
            width: 12
            height: 12
            sourceSize: Qt.size(24, 24)
            source: Style.dark ? "icons/check-black.svg" : "icons/check-white.svg"
        }

        TapHandler {
            onTapped: tick.on = !tick.on
        }
    }

    Word {
        anchors.verticalCenter: parent.verticalCenter
        text: tick.text

        TapHandler {
            onTapped: tick.on = !tick.on
        }
    }
}
