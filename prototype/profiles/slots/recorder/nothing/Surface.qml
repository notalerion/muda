// SPDX-License-Identifier: GPL-3.0-or-later
// Recording in the nothing style: one card (Windows+G) with record, the last 30 seconds, microphone,
// sound and OBS; 3, 2, 1 in dots; and a pill beside the area while it records
import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

ScreenPanel {
    id: root

    slot: "recorder"
    style: "nothing"

    Skin {
        part: root
    }

    content: Item {
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
        RecorderCard {
            anchors.centerIn: parent
            panel: root
        }
    }

    RecordingOverlay {
        id: overlay

        screen: root.screen
        services: root.services
        committed: root.committed
        style: root.style
        fromTop: 48
        frame: overlay.counts ? Theme.fg : Theme.red

        content: RecorderPill {
            recording: overlay
        }
    }
}
