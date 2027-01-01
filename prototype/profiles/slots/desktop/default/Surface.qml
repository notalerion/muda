// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons with Caelestia's colours. Off as it comes; shell/profiles/DesktopHost.qml makes them
import QtQuick
import qs.pieces.desktop
import "../../../styles/default"

DesktopIcons {
    id: root

    skin: DeskSkin {
        tokens: root.tokens
    }
}
