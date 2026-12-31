// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the Surface.qml of each slot of nothing
import QtQuick
import qs.pieces
import "glyph"

PanelSurface {
    id: root

    style: "nothing"
    overBar: true
    Component.onCompleted: Motion.services = root.services

    Skin {
        tokens: root.tokens
        services: root.services
    }
}
