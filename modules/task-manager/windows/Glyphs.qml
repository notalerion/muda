// SPDX-License-Identifier: GPL-3.0-or-later
// Windows draws these icons with its font Segoe Fluent Icons. ./open looks for the owner's own copy;
// without it the free Fluent icons in icons/ take their place.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property string family: font.status === FontLoader.Ready ? font.name : ""
    readonly property var codes: ({
            "menu": 0xe700, "processes": 0xecaa, "performance": 0xe9d9, "startup": 0xec4a, "services": 0xea86, "settings": 0xe713,
            "new-task": 0xefda, "prohibited": 0xe733, "more": 0xe712, "search": 0xe721, "check": 0xe73e, "play": 0xe768, "stop": 0xe71a,
            "restart": 0xe72c, "chevron-right": 0xe76c, "chevron-down": 0xe70d, "chevron-up": 0xe70e,
            "caption-minimize": 0xe921, "caption-maximize": 0xe922, "caption-restore": 0xe923, "caption-close": 0xe8bb
        })

    FontLoader {
        id: font

        source: Quickshell.env("MUDA_ICON_FONT") ? `file://${Quickshell.env("MUDA_ICON_FONT")}` : ""
    }
}
