// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/polkit/WafflePolkit.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.PasswordSurface {
    id: root

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    surfaceNamespace: "muda-polkit-windows"
    leaveTime: Motion.panelOut + 50
    Component.onCompleted: root.syncTheme()
    onTokensChanged: root.syncTheme()

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    content: Component {
        WPolkitContent {
            services: root.services
        }
    }
}
