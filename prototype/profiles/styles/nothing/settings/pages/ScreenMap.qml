// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

ScreenPlaces {
    id: root

    tile: ScreenTile {
        id: tile

        places: root
        radius: 12
        color: tile.selected ? (root.kit?.fg ?? "#f2f2f2") : (root.kit?.inputBg ?? "#0a0a0a")
        border.color: root.kit?.inputBorder ?? "#2a2a2a"

        Text {
            anchors.centerIn: parent
            text: tile.index + 1
            color: (tile.selected ? root.kit?.ink : root.kit?.fg) ?? "#f2f2f2"
            font.family: root.kit?.dotFont ?? root.kit?.monoFont ?? "Space Mono"
            font.pixelSize: 24
        }

        Rectangle {
            visible: tile.main
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            width: 6
            height: 6
            radius: 3
            color: root.kit?.accent ?? "#d71921"
        }
    }
}
