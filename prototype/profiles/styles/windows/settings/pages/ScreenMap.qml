// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// The numbered screens as they stand, in their real size; drag one to its place
Item {
    id: root

    required property var page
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

        Rectangle {
            id: tile

            required property int index
            readonly property var screen: root.page.screens[tile.index] ?? null
            readonly property var spot: root.drawn.find(s => s.name === tile.screen?.name) ?? null
            readonly property bool selected: tile.screen !== null && tile.screen.name === root.page.screen?.name

            x: root.offX + ((tile.spot?.x ?? 0) - root.minX) * root.zoom + 2
            y: root.offY + ((tile.spot?.y ?? 0) - root.minY) * root.zoom + 2
            z: area.drag.active ? 1 : 0
            width: (tile.spot?.w ?? 0) * root.zoom - 4
            height: (tile.spot?.h ?? 0) * root.zoom - 4
            radius: 4
            color: tile.selected ? (root.kit?.accent ?? "#4cc2ff") : (root.kit?.inputBg ?? "#2d2d2d")
            border.width: 1
            border.color: root.kit?.inputBottomBorder ?? "#9a9a9a"

            Label {
                page: root.page
                anchors.centerIn: parent
                text: tile.index + 1
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: (tile.selected ? root.kit?.accentFg : root.kit?.fg) ?? "#ffffff"
            }

            Rectangle {
                visible: root.page.screens.length > 1 && tile.screen?.name === root.page.main
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                width: parent.width * 0.4
                height: 3
                radius: 1.5
                color: (tile.selected ? root.kit?.accentFg : root.kit?.fg) ?? "#ffffff"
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
                    const name = tile.screen.name;
                    const by = { x: (tile.x - 2 - root.offX) / root.zoom + root.minX - tile.spot.x, y: (tile.y - 2 - root.offY) / root.zoom + root.minY - tile.spot.y };
                    const shift = RealSize.droppedBy(root.list, root.drawn, s => s.name === name, by);
                    const from = root.list.find(s => s.name === name);
                    // The drag took the place of the bindings
                    tile.x = Qt.binding(() => root.offX + ((tile.spot?.x ?? 0) - root.minX) * root.zoom + 2);
                    tile.y = Qt.binding(() => root.offY + ((tile.spot?.y ?? 0) - root.minY) * root.zoom + 2);
                    if (shift && (shift.x !== 0 || shift.y !== 0))
                        root.page.drop(name, from.x + shift.x, from.y + shift.y);
                }
            }
        }
    }
}
