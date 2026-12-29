// SPDX-License-Identifier: GPL-3.0-or-later
// The strip of the magnifier. The default style uses it too.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    slot: "magnifier"
    side: "top"
    passive: true
    zoom: Math.max(1, root.services.magnifier.zoom)
    seen: root.services.magnifier.pointer

    // The seen part moves with the pointer, the strip does not: it goes, and the next key brings it back
    Timer {
        id: goAway

        running: root.open && !over.hovered
        interval: 4000
        onTriggered: root.dismiss()
    }

    Connections {
        target: root.services.magnifier

        function onZoomChanged(): void {
            if (root.open)
                goAway.restart();
        }
    }

    HoverHandler {
        id: over
    }

    card: Row {
        padding: 8
        spacing: 4

        KeyIcon {
            tokens: root.tokens
            theme: root.theme
            text: "−"
            onPressed: root.services.magnifier.step(-1)
        }

        KeyText {
            width: 72
            height: 36
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            tokens: root.tokens
            text: `${Math.round(root.services.magnifier.zoom * 100)} %`
            color: root.theme.fg
            px: 13
        }

        KeyIcon {
            tokens: root.tokens
            theme: root.theme
            text: "+"
            onPressed: root.services.magnifier.step(1)
        }

        KeyIcon {
            tokens: root.tokens
            theme: root.theme
            name: "close"
            onPressed: root.services.magnifier.step(0)
        }
    }
}
