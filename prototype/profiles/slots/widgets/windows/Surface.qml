// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "widgets"
    staysBesideNewWindow: true
    edges: ["top", "bottom", "left"]
    hitArea: Qt.rect(12, 12, Math.max(0, root.width - 32), Math.max(0, root.height - 24))

    view: WidgetsContent {
        services: root.services
        screenName: root.screenName
        availableWidth: root.screen?.width ?? 1920
    }
}
