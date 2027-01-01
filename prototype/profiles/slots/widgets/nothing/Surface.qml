// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    slot: "widgets"
    staysBesideNewWindow: true
    overBar: false

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    view: WidgetsContent {
        services: root.services
        theme: glyphTheme
        screenName: root.screenName
        barAtBottom: root.tokens?.barAtBottom === true
    }
}
