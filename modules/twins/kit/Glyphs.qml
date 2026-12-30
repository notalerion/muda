// SPDX-License-Identifier: GPL-3.0-or-later
// Windows draws these icons with its font Segoe Fluent Icons. ../open looks for the owner's own copy;
// without it the free Fluent icons in icons/ take their place. Also caches system font lookup once.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property var installedFonts: new Set(Qt.fontFamilies())
    readonly property string uiFont: installedFonts.has("Selawik") ? "Selawik" : "Noto Sans"
    readonly property string monoFont: ["Consolas", "Cascadia Mono", "Cascadia Mono NF", "Noto Sans Mono"].find(f => installedFonts.has(f)) ?? "monospace"
    readonly property string family: font.status === FontLoader.Ready ? font.name : ""
    readonly property var codes: ({
            "menu": 0xe700, "settings": 0xe713, "more": 0xe712, "search": 0xe721, "check": 0xe73e, "history": 0xe81c,
            "chevron-right": 0xe76c, "chevron-left": 0xe76b, "chevron-down": 0xe70d, "chevron-up": 0xe70e, "back": 0xe72b,
            "up": 0xe74a, "down": 0xe74b, "add": 0xe710, "dismiss": 0xe711, "edit": 0xe70f, "rotate": 0xe7ad, "delete": 0xe74d,
            "heart": 0xeb51, "heart-filled": 0xeb52, "info": 0xe946, "fullscreen": 0xe740, "zoom-in": 0xe8a3, "zoom-out": 0xe71f,
            "home": 0xe80f, "music": 0xe8d6, "video": 0xe714, "play": 0xf5b0, "pause": 0xf8ae, "previous": 0xf8ac, "next": 0xf8ad,
            "volume": 0xe767, "mute": 0xe74f, "shuffle": 0xe8b1, "repeat": 0xe8ee, "folder": 0xe838, "camera": 0xe722,
            "clock": 0xe823, "queue": 0xe90b, "gallery": 0xe8b9, "date": 0xe787, "programmer": 0xe943,
            "backspace": 0xe94f, "subtract": 0xe949, "multiply": 0xe947, "divide": 0xe94a, "plus": 0xe948, "equals": 0xe94e,
            "caption-minimize": 0xe921, "caption-maximize": 0xe922, "caption-restore": 0xe923, "caption-close": 0xe8bb
        })

    FontLoader {
        id: font

        source: Quickshell.env("MUDA_ICON_FONT") ? `file://${Quickshell.env("MUDA_ICON_FONT")}` : ""
    }
}
