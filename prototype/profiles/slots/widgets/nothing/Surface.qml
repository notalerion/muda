// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    slot: "widgets"
    staysBesideNewWindow: true
    overBar: false

    view: WidgetsContent {
        services: root.services
        screenName: root.screenName
        barAtBottom: root.tokens?.barAtBottom === true
    }
}
