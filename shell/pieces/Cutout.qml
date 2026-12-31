// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/{screenshot,recorder}, where it stood three times
// Everything but `hole` in one tone; without a hole all of it
import QtQuick

Item {
    id: root

    required property color tone
    property rect hole

    readonly property real x0: Math.max(0, Math.min(root.width, root.hole.x))
    readonly property real y0: Math.max(0, Math.min(root.height, root.hole.y))
    readonly property real x1: Math.max(root.x0, Math.min(root.width, root.hole.x + root.hole.width))
    readonly property real y1: Math.max(root.y0, Math.min(root.height, root.hole.y + root.hole.height))

    Rectangle {
        width: root.width
        height: root.y0
        color: root.tone
    }
    Rectangle {
        y: root.y1
        width: root.width
        height: root.height - y
        color: root.tone
    }
    Rectangle {
        y: root.y0
        width: root.x0
        height: root.y1 - root.y0
        color: root.tone
    }
    Rectangle {
        x: root.x1
        y: root.y0
        width: root.width - x
        height: root.y1 - root.y0
        color: root.tone
    }
}
