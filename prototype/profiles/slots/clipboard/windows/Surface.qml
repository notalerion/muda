// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "clipboard"
    fresh: true

    view: ClipboardContent {
        services: root.services
        open: root.open
    }
}
