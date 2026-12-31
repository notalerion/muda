// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph permission prompt UI only: the engine owns the single PolkitAgent.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

PasswordSurface {
    id: root

    surfaceNamespace: "muda-proto-polkit-nothing"
    leaveTime: Motion.panelOut + 50
    dim: Theme.scrim
    Component.onCompleted: Motion.services = root.services

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    content: Component {
        NothingPolkitContent {
            services: root.services
            theme: glyphTheme
        }
    }
}
