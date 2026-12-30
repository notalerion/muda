// SPDX-License-Identifier: GPL-3.0-or-later
// A menu beside the row it belongs to
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    property Item anchorItem: null
    property alias handle: panel.handle
    property alias model: panel.model

    signal done()

    visible: root.anchorItem !== null
    color: "transparent"
    implicitWidth: card.width + 2
    implicitHeight: card.height + 2

    anchor {
        // qmllint disable incompatible-type
        item: root.anchorItem
        adjustment: PopupAdjustment.FlipX | PopupAdjustment.SlideY
        edges: Edges.Top | Edges.Right
        gravity: Edges.Bottom | Edges.Right
        // qmllint enable incompatible-type
    }

    onVisibleChanged: {
        if (root.visible)
            Looks.services?.menuGrab?.hold([root]);
        else
            Looks.services?.menuGrab?.drop([root]);
    }
    Component.onDestruction: Looks.services?.menuGrab?.drop([root])

    WAmbientShadow {
        target: card
    }

    Rectangle {
        id: card

        x: 1
        y: 1
        width: panel.implicitWidth + 2
        height: panel.implicitHeight + 2
        radius: Looks.radius.large
        color: Looks.colors.bg1Base
        border.width: 1
        border.color: Looks.colors.bg0Border

        MenuPanel {
            id: panel

            x: 1
            y: 1
            onDone: root.done()
        }
    }
}
