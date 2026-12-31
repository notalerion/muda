// SPDX-License-Identifier: GPL-3.0-or-later
// Recording in the nothing style: one card (Windows+G) with record, the last 30 seconds, microphone,
// sound and OBS; 3, 2, 1 in dots; and a pill beside the area while it records. The default style and
// styles without this part use it too, in their colours (shell/profiles/CaptureHost.qml).
import QtQuick
import qs.pieces
import "../../../styles/nothing"

ScreenPanel {
    id: root

    slot: "recorder"
    style: "nothing"

    GlyphTheme {
        id: glyph

        tokens: root.tokens
        services: root.services
    }

    content: Item {
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
        RecorderCard {
            anchors.centerIn: parent
            panel: root
            theme: glyph
        }
    }

    RecordingOverlay {
        id: overlay

        screen: root.screen
        services: root.services
        committed: root.committed
        style: root.style
        fromTop: 48

        content: RecorderPill {
            recording: overlay
            theme: glyph
        }
    }
}
