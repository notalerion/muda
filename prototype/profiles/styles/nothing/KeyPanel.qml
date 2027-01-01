// SPDX-License-Identifier: GPL-3.0-or-later
// A panel that a key opens: one card in the middle, at the top or at the bottom of the screen.
// Caelestia's own look uses it too: tokens.plain gives its font, corners and icons.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

PanelSurface {
    id: root

    required property Component card
    property string side: "" // "", "top" or "bottom"
    // Under the magnifier: how much, and where the pointer is (0 to 1). The card stays in the part that is seen
    property real zoom: 1
    property point seen: Qt.point(0.5, 0.5)

    readonly property Stage stage: root.picture as Stage
    readonly property bool hovered: root.stage?.hovered ?? false
    readonly property alias theme: colours

    style: "nothing"
    overBar: !root.passive
    fresh: true
    hitArea: root.passive && root.stage ? root.stage.place : Qt.rect(0, 0, root.width, root.height)
    view: Stage {}

    GlyphTheme {
        id: colours

        tokens: root.tokens
        services: root.services
    }

    component Stage: PanelView {
        id: stage

        readonly property bool hovered: frameHover.hovered
        readonly property rect place: Qt.rect(frame.x, frame.y, frame.width * frame.scale, frame.height * frame.scale)

        focus: false
        firstFocus: null
        motion: way

        AtOnce {
            id: way
        }

        Rectangle {
            anchors.fill: parent
            visible: !root.passive && !root.tokens?.plain
            color: colours.fade(colours.bg, root.side ? 0.35 : 0.78)
        }

        Rectangle {
            id: frame

            readonly property real grown: Math.max(1, Math.min(root.services?.access?.shellText ?? 1, (stage.width - 32) / Math.max(1, width), (stage.height - 96) / Math.max(1, height)))
            readonly property real shrunk: 1 / root.zoom

            x: stage.width * root.seen.x * (1 - shrunk) + (stage.width - width * grown) / 2 * shrunk
            scale: grown * shrunk
            transformOrigin: Item.TopLeft
            y: root.side === "top" ? (root.screen?.height ?? stage.height) * root.seen.y * (1 - shrunk) + 24 * shrunk : root.side === "bottom" ? stage.height - height * grown - 48 : (stage.height - height * grown) / 2
            width: content.width
            height: content.height
            radius: root.tokens?.plain ? 25 : Math.min(44, height / 2)
            color: colours.s1
            border.width: root.tokens?.plain ? 0 : 1
            border.color: colours.s2

            HoverHandler {
                id: frameHover
            }

            // A click on an empty place is not a click beside it
            MouseArea {
                anchors.fill: parent
            }

            Loader {
                id: content

                focus: true
                sourceComponent: root.card
            }
        }
    }
}
