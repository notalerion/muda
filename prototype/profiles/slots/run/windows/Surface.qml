// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "run"
    fresh: true

    view: RunContent {
        services: root.services
    }
}
