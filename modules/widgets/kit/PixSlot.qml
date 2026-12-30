// SPDX-License-Identifier: GPL-3.0-or-later
// A place of 18 x 18 for one program, as in the inventory of a block game
import QtQuick

Item {
    id: root

    required property var w
    property string app: ""
    property bool framed: true
    readonly property var apps: root.w.services.apps
    readonly property bool over: hand.containsMouse && root.app !== ""

    width: 18
    height: 18

    Rectangle {
        visible: root.framed
        anchors.fill: parent
        color: "#ffffff"

        Rectangle {
            width: 17
            height: 17
            color: "#373737"
        }
        Rectangle {
            x: 1
            y: 1
            width: 16
            height: 16
            color: "#8b8b8b"
        }
    }
    Image {
        x: 1
        y: 1
        width: 16
        height: 16
        source: root.app !== "" ? root.apps?.iconFor(root.app) ?? "" : ""
        sourceSize: Qt.size(16 * root.w.unit, 16 * root.w.unit)
    }
    Rectangle {
        visible: root.framed && root.over
        x: 1
        y: 1
        width: 16
        height: 16
        color: "#80ffffff"
    }
    MouseArea {
        id: hand

        anchors.fill: parent
        hoverEnabled: true
        enabled: root.app !== ""
        cursorShape: Qt.PointingHandCursor
        onClicked: root.apps.launch(root.app)
    }
}
