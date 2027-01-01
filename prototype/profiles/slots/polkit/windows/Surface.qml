// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/polkit/WafflePolkit.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.PasswordSurface {
    id: root

    surfaceNamespace: "muda-polkit-windows"
    leaveTime: Motion.panelOut + 50

    Skin {
        part: root
    }

    content: Component {
        WPolkitContent {
            services: root.services
        }
    }
}
