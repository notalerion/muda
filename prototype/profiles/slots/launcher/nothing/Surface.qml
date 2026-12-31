// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/nothing"

GlyphPanel {
    id: root

    slot: "launcher"
    keep: true

    view: LauncherPanel {
        screen: root.screen
        services: root.services
        open: root.open
    }
}
