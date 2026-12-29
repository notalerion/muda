// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// A line to choose: icon, title, one line below, and a mark at the right
Rectangle {
    id: root

    property string title: ""
    property string sub: ""
    property string icon: ""
    property bool chosen: false
    // A box to tick instead of one of several
    property bool box: false
    property bool marks: true
    // A switch
    property bool toggle: false
    default property alias ending: extra.data

    signal clicked

    implicitHeight: Math.max(root.sub !== "" ? 56 : 44, words.implicitHeight + 16)
    radius: Look.small
    color: root.chosen && !root.box && !root.toggle ? Qt.alpha(Look.nothing ? Look.fg : Look.accent, 0.14) : area.containsMouse ? Look.cardHover : Look.card
    border.width: 1
    border.color: root.chosen && !root.box && !root.toggle ? Look.button : Look.line
    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked()

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
    LookIcon {
        id: picture

        visible: root.icon !== ""
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
    }
    Column {
        id: words

        x: root.icon !== "" ? 50 : 16
        width: (extra.children.length > 0 ? extra.x : mark.visible ? mark.x : root.width) - x - 12
        anchors.verticalCenter: parent.verticalCenter

        LookText {
            width: parent.width
            text: root.title
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        LookText {
            visible: root.sub !== ""
            width: parent.width
            soft: true
            text: root.sub
            font.pixelSize: 12
            elide: Text.ElideRight
            maximumLineCount: 2
        }
    }
    Row {
        id: extra

        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
    Rectangle {
        id: mark

        visible: root.marks && extra.children.length === 0
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: root.toggle ? 40 : 20
        height: 20
        radius: root.toggle ? 10 : root.box ? (Look.windows ? 4 : 6) : 10
        color: root.chosen ? Look.button : "transparent"
        border.width: root.chosen ? 0 : 1
        border.color: Look.subfg

        LookIcon {
            anchors.centerIn: parent
            visible: root.chosen && !root.toggle
            name: "check"
            color: Look.buttonFg
            size: 12
        }
        Rectangle {
            visible: root.toggle
            x: root.chosen ? 24 : 4
            y: 4
            width: 12
            height: 12
            radius: 6
            color: root.chosen ? Look.buttonFg : Look.subfg

            Behavior on x {
                NumberAnimation {
                    duration: Look.quick
                }
            }
        }
    }
}
