// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The numbered screens as they stand; drag one to its place
Item {
    id: root

    required property var page
    readonly property var kit: root.page.kit
    readonly property var list: root.page.shown
    readonly property real minX: Math.min(...root.list.map(s => s.x))
    readonly property real minY: Math.min(...root.list.map(s => s.y))
    readonly property real wide: Math.max(...root.list.map(s => s.x + s.w)) - minX
    readonly property real tall: Math.max(...root.list.map(s => s.y + s.h)) - minY
    readonly property real zoom: Math.min(0.1, (width - 80) / wide, (height - 40) / tall)
    readonly property real offX: (width - wide * zoom) / 2
    readonly property real offY: (height - tall * zoom) / 2

    height: 220

    Repeater {
        model: root.page.screens.length

        Rectangle {
            id: tile

            required property int index
            readonly property var screen: root.page.screens[tile.index] ?? null
            readonly property var spot: root.list.find(s => s.name === tile.screen?.name) ?? null
            readonly property bool selected: tile.screen !== null && tile.screen.name === root.page.screen?.name

            x: root.offX + ((tile.spot?.x ?? 0) - root.minX) * root.zoom + 2
            y: root.offY + ((tile.spot?.y ?? 0) - root.minY) * root.zoom + 2
            z: area.drag.active ? 1 : 0
            width: (tile.spot?.w ?? 0) * root.zoom - 4
            height: (tile.spot?.h ?? 0) * root.zoom - 4
            radius: 12
            color: tile.selected ? (root.kit?.fg ?? "#f2f2f2") : (root.kit?.inputBg ?? "#0a0a0a")
            border.width: 1
            border.color: root.kit?.inputBorder ?? "#2a2a2a"

            Text {
                anchors.centerIn: parent
                text: tile.index + 1
                color: (tile.selected ? root.kit?.cardColor : root.kit?.fg) ?? "#f2f2f2"
                font.family: root.kit?.dotFont ?? root.kit?.monoFont ?? "Space Mono"
                font.pixelSize: 24
            }

            Rectangle {
                visible: root.page.screens.length > 1 && tile.screen?.name === root.page.main
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                width: 6
                height: 6
                radius: 3
                color: root.kit?.accent ?? "#d71921"
            }

            MouseArea {
                id: area

                anchors.fill: parent
                cursorShape: root.page.screens.length > 1 ? Qt.SizeAllCursor : Qt.ArrowCursor
                drag.target: root.page.screens.length > 1 ? tile : null
                drag.threshold: 4
                onPressed: root.page.chosen = tile.screen.name
                onReleased: {
                    if (!drag.active)
                        return;
                    const s = tile.spot;
                    const x = root.minX + (tile.x - 2 - root.offX) / root.zoom;
                    const y = root.minY + (tile.y - 2 - root.offY) / root.zoom;
                    // The drag took the place of the bindings
                    tile.x = Qt.binding(() => root.offX + ((tile.spot?.x ?? 0) - root.minX) * root.zoom + 2);
                    tile.y = Qt.binding(() => root.offY + ((tile.spot?.y ?? 0) - root.minY) * root.zoom + 2);
                    root.page.drop(s.name, x, y);
                }
            }
        }
    }
}
