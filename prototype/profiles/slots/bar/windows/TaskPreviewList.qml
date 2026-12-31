// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell

// The windows of one app: thumbnails side by side, or titles below each other when they do not fit
Flickable {
    id: root

    required property var services
    property var windows: []
    // Hidden previews must not capture anything
    property bool showing: true
    property real maxWidth: 1920
    property real maxHeight: 800

    readonly property int spacing: 4
    readonly property int tileWidth: 218 // the widest thumbnail with its margins
    readonly property bool compact: root.windows.length * (root.tileWidth + root.spacing) - root.spacing > root.maxWidth

    signal windowActivated()
    property Item draggedTile: null

    implicitWidth: Math.min(root.maxWidth, root.compact ? 300 : grid.implicitWidth)
    implicitHeight: Math.min(root.maxHeight, grid.implicitHeight)
    contentWidth: root.width
    contentHeight: grid.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: root.contentHeight > root.height
    clip: root.interactive

    GridLayout {
        id: grid

        width: root.width
        columns: root.compact ? 1 : Math.max(1, root.windows.length)
        rowSpacing: 0
        columnSpacing: root.spacing

        Repeater {
            model: ScriptModel { values: root.windows.map(w => w.address) }

            WindowPreview {
                id: tile

                required property string modelData

                Layout.fillWidth: true
                toplevel: root.windows.find(w => w.address === tile.modelData) ?? null
                services: root.services
                compact: root.compact
                showing: root.showing
                onWindowActivated: root.windowActivated()
                onDraggedChanged: {
                    if (tile.dragged)
                        root.draggedTile = tile;
                    else if (root.draggedTile === tile)
                        root.draggedTile = null;
                }
            }
        }
    }
}
