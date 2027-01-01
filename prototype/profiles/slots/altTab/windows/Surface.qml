// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.SwitcherSurface {
    id: root

    surfaceNamespace: "muda-proto-altTab-windows"

    Skin {
        part: root
    }

    Backdrop {
        readonly property size card: Qt.size(root.view?.width ?? 0, root.view?.height ?? 0)

        screen: root.screen
        bus: root.bus
        slot: "altTab"
        open: root.visible && root.open
        panel: Qt.rect(Math.round((area.width - card.width) / 2), Math.round((area.height - card.height) / 2), card.width, card.height)
        onPressed: root.closeSlot()
    }

    panel: Component {
        Pieces.SwitcherWindow {
            surface: root
            view: content
            implicitWidth: Math.max(1, content.cardWindowWidth)
            implicitHeight: Math.max(1, content.cardWindowHeight)

            AltTabContent {
                id: content

                anchors.fill: parent
                visible: root.panelActive
                services: root.services
                screenName: root.screenName
                panelVisible: root.panelActive
                availableWidth: root.screen?.width ?? 1920
                availableHeight: root.screen?.height ?? 1032
            }
        }
    }
}
