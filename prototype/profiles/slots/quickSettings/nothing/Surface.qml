// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    slot: "quickSettings"
    keep: true

    view: QuickPanel {
        screen: root.screen
        tokens: root.tokens
        services: root.services
        bus: root.bus
        open: root.open
    }
}
