// SPDX-License-Identifier: GPL-3.0-or-later
// Recording: the Game Bar (Windows+G), and what the Snipping Tool shows while it records.
import QtQuick
import qs.pieces
import "../../../styles/windows"

ScreenPanel {
    id: root

    property var boxesOpen: ({ capture: true, audio: true, performance: true, obs: true, settings: false })

    slot: "recorder"
    style: "windows"
    lingers: true

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    content: GameBar {
        panel: root
    }

    RecordingOverlay {
        id: overlay

        screen: root.screen
        services: root.services
        committed: root.committed
        style: root.style
        keptBelow: 48
        frame: overlay.counts ? "#ffffff" : Looks.colors.danger

        content: RecordOverlay {
            recording: overlay
        }
    }
}
