// SPDX-License-Identifier: GPL-3.0-or-later
// A row of programs with its heading. Shift and the wheel, the arrows or a finger move it; the plain wheel moves the page
pragma ComponentBehavior: Bound

import QtQuick
import "parts" as Parts

Column {
    id: root

    property var model: null
    property var look: null
    property string title: ""
    property string kind: ""            // not empty: the heading opens all of it
    property var ids: []

    spacing: 10

    Item {
        width: parent.width
        height: 40

        Parts.Words {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            width: arrows.x - x - 8
            look: root.look
            strong: true
            font.pixelSize: 20
            text: root.title
            Accessible.role: Accessible.Heading
        }

        Row {
            id: arrows

            anchors.right: parent.right
            spacing: 4

            Parts.Press {
                visible: root.kind !== ""
                look: root.look
                text: root.model.tr("Show all")
                onClicked: root.model.visit("kind", root.kind)
            }

            Parts.Press {
                visible: list.contentWidth > list.width
                enabled: !list.atXBeginning
                look: root.look
                icon: "chevron_left"
                says: root.model.tr("Back")
                onClicked: list.turn(-1)
            }

            Parts.Press {
                visible: list.contentWidth > list.width
                enabled: !list.atXEnd
                look: root.look
                icon: "chevron_right"
                says: root.model.tr("More")
                onClicked: list.turn(1)
            }
        }
    }

    ListView {
        id: list

        // As many whole cards as fit
        readonly property int across: Math.max(1, Math.floor((width + spacing) / 268))

        function turn(way: int): void {
            const step = width + spacing;
            slide.to = Math.max(0, Math.min(contentWidth - width, (Math.round(contentX / step) + way) * step));
            slide.restart();
        }

        width: parent.width
        height: 128
        orientation: ListView.Horizontal
        spacing: 10
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        model: root.ids

        delegate: Card {
            required property string modelData

            width: Math.floor((list.width + list.spacing) / list.across) - list.spacing
            model: root.model
            look: root.look
            ident: modelData
            onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(root.ids.indexOf(modelData), ListView.Contain)
        }

        NumberAnimation {
            id: slide

            target: list
            property: "contentX"
            duration: root.look.time(350)
            easing.type: Easing.OutCubic
        }
    }
}
