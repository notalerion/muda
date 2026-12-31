// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/wall/Walls.qml, its window (GPL-3.0)
import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

GlyphPanel {
    id: root

    slot: "wallpaper"
    fresh: true

    view: PanelView {
        id: view

        focus: false
        firstFocus: null
        motion: way

        PanelMotion {
            id: way

            enterTime: Theme.t
            exitTime: Theme.t
            enterCurve: Theme.glide
            exitCurve: Theme.glide
        }

        Walls {
            screen: root.screen
            services: root.services
            t: way.progress
            onClosed: view.closeRequested()
        }
    }
}
