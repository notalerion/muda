// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons with Caelestia's colours. Off as it comes; shell/profiles/DesktopHost.qml makes them
pragma ComponentBehavior: Bound

import QtQuick
import "../windows" as Engine

Engine.Surface {
    id: root

    tileSkin: ({ font: root.tokens?.fontFamily ?? "Rubik", capitals: false, radius: 12, mark: root.tokens?.accent ?? "#8aadf4" })
    menuSkin: ({
        pane: root.tokens?.surface ?? "#24273a", border: root.tokens?.border ?? "#363a4f", fg: root.tokens?.fg ?? "#cad3f5",
        hint: root.tokens?.muted ?? "#6e738d", line: root.tokens?.border ?? "#363a4f", plate: root.tokens?.border ?? "#363a4f",
        accent: root.tokens?.accent ?? "#8aadf4", radius: 16, plateRadius: 10, rowHeight: 34, font: root.tokens?.fontFamily ?? "Rubik", capitals: false
    })
}
