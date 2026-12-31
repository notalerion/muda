// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    slot: "taskView"
    covers: true
    overBar: false

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    view: TaskViewContent {
        services: root.services
        theme: glyphTheme
        screenName: root.screenName
        panelVisible: root.alive
        screenWidth: root.screen?.width ?? root.width
        screenHeight: root.screen?.height ?? root.height
    }
}
