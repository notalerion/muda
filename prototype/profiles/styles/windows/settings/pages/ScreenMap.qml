// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

ScreenPlaces {
    id: root

    tile: ScreenTile {
        id: tile

        places: root
        radius: 4
        color: tile.selected ? (root.kit?.accent ?? "#4cc2ff") : (root.kit?.inputBg ?? "#2d2d2d")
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
            visible: tile.main
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 5
            width: parent.width * 0.4
            height: 3
            radius: 1.5
            color: (tile.selected ? root.kit?.accentFg : root.kit?.fg) ?? "#ffffff"
        }
    }
}
