// SPDX-License-Identifier: GPL-3.0-or-later
// A row of the lists: joined to its neighbours, with the heading of its group above the first one.
// Opens to show more. What is in the open part and at the right end comes from the row itself.
import QtQuick

Item {
    id: root

    property var look: null
    property string heading: ""         // not empty: a new group starts here
    property bool last: false
    property bool chosen: false
    property bool open: false
    property string title: ""
    property string under: ""
    property alias front: front.data    // 40 x 40, left
    property alias end: end.data        // right, before the arrow
    property Component more: null
    readonly property alias hovered: mouse.containsMouse
    property bool first: heading !== ""
    property bool foremost: false            // the first of the whole list
    readonly property int above: heading === "" ? 0 : foremost ? 28 : 46
    signal clicked

    height: card.y + card.height + (last ? 0 : 2)
    Accessible.role: Accessible.ListItem
    Accessible.name: `${title}. ${under}`
    Accessible.onPressAction: root.clicked()

    Words {
        visible: root.heading !== ""
        x: 12
        y: root.above - 28
        width: parent.width - 24
        look: root.look
        strong: true
        color: root.look.dim
        text: root.heading
        Accessible.role: Accessible.Heading
    }

    Rectangle {
        id: card

        readonly property real shut: root.open ? 20 : 4

        y: root.above
        width: parent.width
        height: 64 + (body.active ? (body.item?.implicitHeight ?? 0) * body.shown : 0)
        clip: body.active
        color: Qt.tint(root.open ? root.look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1") : root.look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(root.look.text, mouse.containsMouse && !root.open ? 0.06 : 0))
        topLeftRadius: root.first ? 24 : shut
        topRightRadius: topLeftRadius
        bottomLeftRadius: root.last ? 24 : shut
        bottomRightRadius: bottomLeftRadius
        border.width: root.chosen ? 2 : 0
        border.color: root.look.accentColor

        Behavior on color {
            ColorAnimation {
                duration: root.look.time(120)
            }
        }

        MouseArea {
            id: mouse

            width: parent.width
            height: 64
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }

        Item {
            id: front

            x: 14
            y: 12
            width: 40
            height: 40
        }

        Column {
            x: 68
            y: Math.round((64 - height) / 2)
            width: end.x - x - 12
            spacing: 2

            Words {
                width: parent.width
                look: root.look
                font.pixelSize: 15
                strong: true
                text: root.title
            }

            Words {
                width: parent.width
                visible: text !== ""
                look: root.look
                color: root.look.dim
                font.pixelSize: 13
                text: root.under
            }
        }

        Row {
            id: end

            anchors.right: arrow.left
            anchors.rightMargin: 8
            height: 64
            spacing: 12
        }

        Symbol {
            id: arrow

            anchors.right: parent.right
            anchors.rightMargin: 16
            height: 64
            color: root.look.dim
            text: "expand_more"
            rotation: root.open ? 180 : 0

            Behavior on rotation {
                NumberAnimation {
                    duration: root.look.time(200)
                    easing.type: Easing.OutCubic
                }
            }
        }

        Loader {
            id: body

            property real shown: root.open ? 1 : 0

            y: 64
            width: parent.width
            active: root.open || shown > 0
            opacity: shown
            sourceComponent: root.more

            Behavior on shown {
                NumberAnimation {
                    duration: root.look.time(250)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
