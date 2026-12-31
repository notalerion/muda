// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/wallpaper of default and windows
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

ListView {
    id: root

    required property WallpaperSurface panel
    required property Component tile
    readonly property int tileWidth: Math.floor((width - (panel.cols - 1) * spacing) / panel.cols)

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: ScriptModel {
        objectProp: "id"
        values: root.panel.choice.rows(root.panel.cols)
    }

    delegate: Row {
        id: row

        required property var modelData

        spacing: root.spacing

        Repeater {
            model: ScriptModel {
                objectProp: "id"
                values: row.modelData.items
            }
            delegate: root.tile
        }
    }

    Connections {
        target: root.panel.choice

        function onStepped(): void {
            root.positionViewAtIndex(Math.floor(root.panel.choice.index / root.panel.cols), ListView.Contain);
        }
    }
}
