// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/ScreenMap.qml of windows and nothing, where each had its own
// The numbered screens as they stand, in their real size; drag one to its place. `tile` is a ScreenTile with the look of the style.
import QtQuick

Item {
    id: root

    required property var page
    required property Component tile
    readonly property var kit: root.page.kit
    readonly property var list: root.page.shown
    readonly property var drawn: RealSize.drawnScreens(root.list)
    readonly property real minX: Math.min(...root.drawn.map(s => s.x))
    readonly property real minY: Math.min(...root.drawn.map(s => s.y))
    readonly property real wide: Math.max(...root.drawn.map(s => s.x + s.w)) - minX
    readonly property real tall: Math.max(...root.drawn.map(s => s.y + s.h)) - minY
    readonly property real largest: 192 / Math.max(...root.drawn.map(s => Math.max(s.w, s.h)))
    readonly property real zoom: Math.min(largest, (width - 80) / wide, (height - 40) / tall)
    readonly property real offX: (width - wide * zoom) / 2
    readonly property real offY: (height - tall * zoom) / 2

    height: 220

    Repeater {
        model: root.page.screens.length
        delegate: root.tile
    }
}
