// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons with Caelestia's colours. Off as it comes; shell/profiles/DesktopHost.qml makes them
import QtQuick
import qs.pieces.desktop

DesktopIcons {
    id: root

    skin: DesktopSkin {
        font: root.tokens?.fontFamily ?? "Rubik"
        accent: root.tokens?.accent ?? "#8aadf4"
        fg: root.tokens?.fg ?? "#cad3f5"
        soft: root.tokens?.muted ?? "#6e738d"
        pane: root.tokens?.surface ?? "#24273a"
        border: root.tokens?.border ?? "#363a4f"
    }
}
