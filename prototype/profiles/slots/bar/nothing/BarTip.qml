// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at WPopupToolTip.qml of the windows style
import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var bar
    property point at
    property string text: ""

    visible: root.text !== ""
    color: "transparent"
    implicitWidth: Math.ceil(card.width * stage.s)
    implicitHeight: Math.ceil(card.height * stage.s)
    mask: Region {}
    anchor {
        // qmllint disable incompatible-type
        item: root.bar.ground
        rect: root.bar.vert ? Qt.rect(root.bar.ground.width + 8, root.at.y, 1, 1) : Qt.rect(root.at.x, root.bar.ground.height + 8, 1, 1)
        edges: Edges.Top | Edges.Left
        gravity: root.bar.vert ? Edges.Right : Edges.Bottom
        adjustment: PopupAdjustment.Slide
        // qmllint enable incompatible-type
    }

    Stage {
        id: stage

        grows: true
        screen: root.bar.screen

        Rectangle {
            id: card

            width: label.width + 28
            height: 34
            radius: Theme.corner(17)
            color: Theme.surf("bar")
            border { width: 1; color: Theme.rim("bar") }

            Lb {
                id: label

                anchors.centerIn: parent
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                text: root.text
                color: Theme.fg
                px: 11
            }
        }
    }
}
