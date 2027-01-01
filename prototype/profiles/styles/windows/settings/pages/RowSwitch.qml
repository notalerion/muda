// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../.." as Style

// "On" and a switch at the right of a card that also leads somewhere
Item {
    id: root

    property var page: null
    property bool on: false

    signal moved(on: bool)

    anchors.right: parent?.right
    anchors.rightMargin: 48
    anchors.verticalCenter: parent?.verticalCenter
    width: word.width + 52
    height: 40

    Label {
        id: word

        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        text: root.page?.tr(root.on ? "On" : "Off") ?? ""
    }

    Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        height: 20
        radius: 10
        color: root.on ? root.page.kit.accent : root.page.kit.switchOffBg
        border.width: root.on ? 0 : 1
        border.color: root.page.kit.switchOffBorder

        Rectangle {
            x: root.on ? 24 : 4
            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 12
            radius: 6
            color: root.on ? root.page.kit.accentFg : root.page.kit.switchOffKnob

            Behavior on x {
                NumberAnimation {
                    duration: Style.Motion.time(110)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    TapArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.moved(!root.on)
    }
}
