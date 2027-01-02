// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/common/widgets/FocusedScrollMouseArea.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

MouseArea {
    id: root

    property bool hovered: false
    property real lastScrollX: 0
    property real lastScrollY: 0
    property bool trackingScroll: false
    property real moveThreshold: 20
    property int scrollAccumulated: 0

    signal scrollUp(delta: int)
    signal scrollDown(delta: int)
    signal movedAway()

    acceptedButtons: Qt.LeftButton
    hoverEnabled: true

    onEntered: root.hovered = true

    onExited: {
        root.hovered = false;
        root.trackingScroll = false;
    }

    onWheel: event => {
        // One step per notch (120); a touchpad sends many small deltas
        if (Math.sign(event.angleDelta.y) !== Math.sign(root.scrollAccumulated))
            root.scrollAccumulated = 0;
        root.scrollAccumulated += event.angleDelta.y;
        if (Math.abs(root.scrollAccumulated) >= 120) {
            if (root.scrollAccumulated < 0)
                root.scrollDown(root.scrollAccumulated);
            else
                root.scrollUp(root.scrollAccumulated);
            root.scrollAccumulated = 0;
        }
        root.lastScrollX = event.x;
        root.lastScrollY = event.y;
        root.trackingScroll = true;
    }

    onPositionChanged: mouse => {
        if (root.trackingScroll) {
            const dx = mouse.x - root.lastScrollX;
            const dy = mouse.y - root.lastScrollY;
            if (dx * dx + dy * dy > root.moveThreshold * root.moveThreshold) {
                root.movedAway();
                root.trackingScroll = false;
            }
        }
    }

    onContainsMouseChanged: {
        if (!root.containsMouse && root.trackingScroll) {
            root.movedAway();
            root.trackingScroll = false;
        }
    }
}
