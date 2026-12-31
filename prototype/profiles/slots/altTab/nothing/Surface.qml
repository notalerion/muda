// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Alt+Tab window switcher surface.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

SwitcherSurface {
    id: root

    surfaceNamespace: "muda-proto-altTab-nothing"

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    panel: Component {
        SwitcherWindow {
            surface: root
            view: content

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            AltTabContent {
                id: content

                anchors.fill: parent
                visible: root.panelActive
                services: root.services
                theme: glyphTheme
                screenName: root.screenName
                panelVisible: root.panelActive
            }
        }
    }
}
