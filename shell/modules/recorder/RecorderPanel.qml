// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder/nothing/Surface.qml, drawn with the components of Caelestia
// Recording without a style: the card of Windows+G, and what stands on the screen while it counts down and records
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.pieces

ScreenPanel {
    id: root

    slot: "recorder"
    style: "default"

    content: Item {
        Config.screen: root.screenName
        Tokens.screen: root.screenName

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
        frame: overlay.counts ? Colours.palette.primary : Colours.palette.error

        content: RecorderStrip {
            Config.screen: root.screenName
            Tokens.screen: root.screenName
            recording: overlay
        }
    }
}
