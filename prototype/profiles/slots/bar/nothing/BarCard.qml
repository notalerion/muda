// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
// A card beside the bar: comes while `hot`, stays while the pointer is on it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var bar
    required property Component content
    property point at
    property int padding: 12
    property bool hot: false
    property bool allowed: true
    property int delay: 180
    property bool open: false
    property bool hovered: false
    property int uprightGravity: Edges.Right
    property int lyingGravity: Edges.Bottom
    property real t: root.open ? 1 : 0

    function show(): void {
        soon.stop();
        root.open = true;
    }

    function close(): void {
        soon.stop();
        root.open = false;
    }

    onHotChanged: {
        soon.stop();
        late.stop();
        if (!root.hot)
            late.start();
        else if (root.allowed)
            soon.start();
    }

    Timer { id: soon; interval: root.delay; onTriggered: root.open = true }
    Timer { id: late; interval: 300; onTriggered: root.open = false }

    Behavior on t { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
    visible: t > 0
    onVisibleChanged: {
        if (!visible)
            root.hovered = false;
    }
    anchor {
        // qmllint disable incompatible-type
        item: root.bar.ground
        rect: root.bar.vert ? Qt.rect(root.bar.ground.width + 14, root.at.y, 1, 1) : Qt.rect(root.at.x, root.bar.ground.height + 14, 1, 1)
        edges: Edges.Top | Edges.Left
        gravity: root.bar.vert ? root.uprightGravity : root.lyingGravity
        adjustment: PopupAdjustment.Slide
        // qmllint enable incompatible-type
    }
    implicitWidth: Math.ceil(card.implicitWidth * stage.s) || 1
    implicitHeight: Math.ceil(card.implicitHeight * stage.s) || 1
    color: "transparent"

    Stage {
        id: stage

        screen: root.bar.screen

        Loader {
            id: card

            active: root.visible
            sourceComponent: Rectangle {
                implicitWidth: inside.width + root.padding * 2
                implicitHeight: inside.height + root.padding * 2
                radius: Theme.corner(36)
                color: Theme.surf("bar")
                border { width: 1; color: Theme.rim("bar") }
                opacity: root.t
                transform: Translate { x: root.bar.vert ? -16 * (1 - root.t) : 0; y: root.bar.vert ? 0 : -16 * (1 - root.t) }
                HoverHandler { onHoveredChanged: root.hovered = hovered }

                Loader {
                    id: inside

                    x: root.padding
                    y: root.padding
                    sourceComponent: root.content
                }
            }
        }
    }
}
