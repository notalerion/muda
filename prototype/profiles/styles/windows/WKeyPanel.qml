// SPDX-License-Identifier: GPL-3.0-or-later
// A panel that a key opens, above the taskbar ("bottom", "right"), in the middle or at the top
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

WPanel {
    id: root

    required property Component card
    property string side: "bottom"
    // Under the magnifier: how much, and where the pointer is (0 to 1). The card stays in the part that is seen
    property real zoom: 1
    property point seen: Qt.point(0.5, 0.5)

    readonly property Stage stage: root.picture as Stage
    readonly property bool hovered: root.stage?.hovered ?? false

    fresh: true
    hitArea: root.passive && root.stage ? root.stage.place : Qt.rect(0, 0, root.width, root.height)
    view: Stage {}

    component Stage: PanelView {
        id: stage

        readonly property real away: 1 - way.progress
        readonly property bool hovered: frameHover.hovered
        readonly property rect place: Qt.rect(frame.x, frame.y, frame.width * frame.scale, frame.height * frame.scale)

        focus: false
        firstFocus: null
        motion: way

        PanelMotion {
            id: way

            enterTime: 200
            exitTime: 120
            enterCurve: [0, 0, 0, 1, 1, 1]
        }

        WPane {
            id: frame

            x: root.side === "right" ? stage.width - width - 12 : stage.width * root.seen.x * (1 - scale) + (stage.width - width) / 2 * scale
            scale: 1 / root.zoom
            transformOrigin: Item.TopLeft
            y: root.side === "top" ? (root.screen?.height ?? stage.height) * root.seen.y * (1 - scale) + (12 - 24 * stage.away) * scale : root.side === "middle" ? (stage.height - height) / 2 + 12 * stage.away : stage.height - height - 12 + 32 * stage.away
            opacity: way.fadeOnly ? way.fade : way.progress
            focus: true
            contentItem: content

            HoverHandler {
                id: frameHover
            }

            Loader {
                id: content

                focus: true
                sourceComponent: root.card
            }
        }
    }
}
