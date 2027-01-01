// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

Rectangle {
    id: root

    required property var entry
    required property var tr
    property bool current: false
    property bool opened: false

    signal chosen(modifiers: int)
    signal wordsChosen
    signal more
    signal pinned
    signal removed

    implicitHeight: Math.max(76, body.height + 24) + (root.opened ? actions.height + 8 : 0)
    radius: Looks.radius.medium
    color: area.pressed ? Looks.colors.bg2Active : area.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2
    border.width: root.current ? 2 : 1
    border.color: root.current ? Looks.colors.fg : Looks.colors.bg2Border

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: mouse => root.chosen(mouse.modifiers)
    }

    Item {
        id: body

        x: 12
        y: 12
        width: parent.width - 60
        height: root.entry.kind === "image" ? picture.height : words.height

        WText {
            id: words

            width: parent.width
            visible: root.entry.kind !== "image"
            text: root.entry.text
            font.pixelSize: Looks.font.pixelSize.large
            wrapMode: Text.Wrap
            maximumLineCount: 5
            elide: Text.ElideRight
        }

        Image {
            id: picture

            readonly property real ratio: picture.implicitWidth > 0 ? picture.implicitHeight / picture.implicitWidth : 0.5

            visible: root.entry.kind === "image"
            width: Math.min(parent.width, picture.implicitWidth, 140 / picture.ratio)
            height: picture.width * picture.ratio
            source: root.entry.picture ? "file://" + root.entry.picture : ""
            sourceSize: Qt.size(560, 560)
            cache: false
            asynchronous: true
            smooth: true
        }
    }

    WPanelIconButton {
        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 6
        implicitWidth: 32
        implicitHeight: 32
        iconName: "more"
        iconSize: 16
        genuine: true
        onClicked: root.more()

        WToolTip {
            text: root.tr("See more")
        }
    }

    WPanelIconButton {
        anchors.right: parent.right
        anchors.rightMargin: 6
        y: Math.max(76, body.height + 24) - 38
        implicitWidth: 32
        implicitHeight: 32
        iconName: root.entry.pinned ? "pin-off" : "pin"
        iconSize: 16
        onClicked: root.pinned()

        WToolTip {
            text: root.entry.pinned ? root.tr("Unpin item") : root.tr("Pin item")
        }
    }

    Column {
        id: actions

        visible: root.opened
        x: 6
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6

        Action {
            visible: root.entry.kind === "text"
            sign: "clipboard"
            says: root.tr("Paste as text")
            onClicked: root.wordsChosen()
        }

        Action {
            sign: "delete"
            says: root.tr("Delete")
            onClicked: root.removed()
        }
    }

    component Action: WBorderlessButton {
        id: action

        required property string sign
        required property string says

        implicitHeight: 32
        implicitWidth: label.x + label.implicitWidth + 24
        Accessible.name: action.says

        contentItem: Item {
            FluentIcon {
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 16
                icon: action.sign
            }
            WText {
                id: label

                x: 28
                anchors.verticalCenter: parent.verticalCenter
                text: action.says
            }
        }
    }
}
